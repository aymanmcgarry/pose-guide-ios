import AVFoundation
import SwiftUI
import UIKit

/// Runs the capture session on its own queue, as Apple asks.
final class CameraEngine: NSObject, AVCapturePhotoCaptureDelegate, @unchecked Sendable {
    let session = AVCaptureSession()
    private let output = AVCapturePhotoOutput()
    private let queue = DispatchQueue(label: "camera")
    private var input: AVCaptureDeviceInput?
    private var rotation: AVCaptureDevice.RotationCoordinator?
    private var waiting: CheckedContinuation<Data?, Never>?
    private var pressure: NSKeyValueObservation?
    /// The camera's own zoom number that the person knows as 1.
    private var normal: CGFloat = 1
    private(set) var zooms: [Double] = [1]

    override init() {
        super.init()
        let center = NotificationCenter.default
        center.addObserver(forName: .NSProcessInfoPowerStateDidChange, object: nil, queue: nil) { [weak self] _ in
            self?.queue.async { self?.easeOff() }
        }
        // iOS restarted its camera service. No photo is coming from the old one, so let the button go and start again.
        center.addObserver(forName: AVCaptureSession.runtimeErrorNotification, object: session, queue: nil) { [weak self] _ in
            self?.queue.async {
                guard let self else { return }
                self.answer(nil)
                if self.input != nil, !self.session.isRunning { self.session.startRunning() }
            }
        }
    }

    /// A warm phone or Low Power Mode gets fewer pictures a second in the viewfinder. The photos stay the same.
    static func isEasy(lowPower: Bool, pressure: AVCaptureDevice.SystemPressureState.Level) -> Bool {
        lowPower || pressure == .serious || pressure == .critical
    }

    private func easeOff() {
        guard let device = input?.device else { return }
        let easy = Self.isEasy(lowPower: ProcessInfo.processInfo.isLowPowerModeEnabled, pressure: device.systemPressureState.level)
        let slow = CMTime(value: 1, timescale: 20)
        guard device.activeFormat.videoSupportedFrameRateRanges.contains(where: { $0.minFrameRate <= 20 && $0.maxFrameRate >= 20 }),
              (try? device.lockForConfiguration()) != nil else { return }
        // An invalid time means the camera's own normal speed.
        device.activeVideoMinFrameDuration = easy ? slow : .invalid
        device.unlockForConfiguration()
    }

    private func answer(_ data: Data?) {
        waiting?.resume(returning: data)
        waiting = nil
    }

    func start(front: Bool) async {
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            queue.async {
                self.configure(front: front)
                self.easeOff()
                if self.input != nil, !self.session.isRunning { self.session.startRunning() }
                done.resume()
            }
        }
    }

    func stop() { queue.async { if self.session.isRunning { self.session.stopRunning() } } }

    private func configure(front: Bool) {
        let position: AVCaptureDevice.Position = front ? .front : .back
        if input?.device.position == position { return }
        // The first kind this iPhone has. The ones with several lenses change lens by themselves when zooming.
        let kinds: [AVCaptureDevice.DeviceType] = [.builtInTripleCamera, .builtInDualWideCamera, .builtInDualCamera, .builtInWideAngleCamera]
        guard let device = AVCaptureDevice.DiscoverySession(deviceTypes: kinds, mediaType: .video, position: position).devices.first,
              let next = try? AVCaptureDeviceInput(device: device) else { return }
        session.beginConfiguration()
        defer { session.commitConfiguration() }
        session.sessionPreset = .photo
        if let input { session.removeInput(input) }
        guard session.canAddInput(next) else {
            if let input { session.addInput(input) }
            return
        }
        session.addInput(next)
        input = next
        let wide = device.constituentDevices.first?.deviceType == .builtInUltraWideCamera
        normal = wide ? device.virtualDeviceSwitchOverVideoZoomFactors.first.map { CGFloat(truncating: $0) } ?? 1 : 1
        zooms = front ? [1] : (wide ? [0.5, 1, 2] : [1, 2])
        if !session.outputs.contains(output), session.canAddOutput(output) { session.addOutput(output) }
        output.maxPhotoQualityPrioritization = .quality
        if let largest = device.activeFormat.supportedMaxPhotoDimensions.max(by: { $0.width < $1.width }) {
            output.maxPhotoDimensions = largest
        }
        rotation = AVCaptureDevice.RotationCoordinator(device: device, previewLayer: nil)
        pressure = device.observe(\.systemPressureState) { [weak self] _, _ in self?.queue.async { self?.easeOff() } }
        if (try? device.lockForConfiguration()) != nil {
            if device.isFocusModeSupported(.continuousAutoFocus) { device.focusMode = .continuousAutoFocus }
            if device.isExposureModeSupported(.continuousAutoExposure) { device.exposureMode = .continuousAutoExposure }
            device.videoZoomFactor = normal
            device.unlockForConfiguration()
        }
    }

    func setZoom(_ zoom: Double) {
        queue.async {
            guard let device = self.input?.device, (try? device.lockForConfiguration()) != nil else { return }
            device.videoZoomFactor = min(max(self.normal * zoom, device.minAvailableVideoZoomFactor), device.maxAvailableVideoZoomFactor)
            device.unlockForConfiguration()
        }
    }

    /// The photo file exactly as the camera made it. The outline is never part of it.
    func capture(flash: Bool) async -> Data? {
        await withCheckedContinuation { (done: CheckedContinuation<Data?, Never>) in
            queue.async {
                guard self.waiting == nil, self.session.isRunning, let link = self.output.connection(with: .video) else {
                    done.resume(returning: nil)
                    return
                }
                self.waiting = done
                if let angle = self.rotation?.videoRotationAngleForHorizonLevelCapture, link.isVideoRotationAngleSupported(angle) {
                    link.videoRotationAngle = angle
                }
                if link.isVideoMirroringSupported {
                    link.automaticallyAdjustsVideoMirroring = false
                    // A selfie is saved the way it looked on screen, so the pose still matches.
                    link.isVideoMirrored = self.input?.device.position == .front
                }
                let settings = AVCapturePhotoSettings()
                settings.photoQualityPrioritization = .balanced
                if flash, self.output.supportedFlashModes.contains(.on) { settings.flashMode = .on }
                settings.maxPhotoDimensions = self.output.maxPhotoDimensions
                self.output.capturePhoto(with: settings, delegate: self)
            }
        }
    }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        let data = error == nil ? photo.fileDataRepresentation() : nil
        queue.async { self.answer(data) }
    }

    /// Always the last call for a photo, also when a call or another app cut it off.
    func photoOutput(_ output: AVCapturePhotoOutput, didFinishCaptureFor settings: AVCaptureResolvedPhotoSettings, error: Error?) {
        queue.async { self.answer(nil) }
    }
}

struct CameraPreview: UIViewRepresentable {
    let engine: CameraEngine

    final class Layer: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var preview: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
    }

    func makeUIView(context: Context) -> Layer {
        let view = Layer()
        view.preview.session = engine.session
        view.preview.videoGravity = .resizeAspectFill
        return view
    }

    func updateUIView(_ view: Layer, context: Context) {
        if let link = view.preview.connection, link.isVideoRotationAngleSupported(90) { link.videoRotationAngle = 90 }
    }
}
