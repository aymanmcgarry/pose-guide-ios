import AVFoundation
import SwiftUI
import UIKit

@MainActor
@Observable
final class Camera {
    enum Permission { case unknown, allowed, refused }

    private(set) var permission: Permission = .unknown
    private(set) var front = false
    private(set) var ready = false
    /// Set while iOS keeps the camera from us. It comes back by itself.
    private(set) var pause: Pause?
    let engine = CameraEngine()

    enum Pause {
        case inUse, tooWarm
        var message: String {
            switch self {
            case .inUse: "Another app or a call is using the camera. It comes back when that ends."
            case .tooWarm: "Your iPhone is too warm for the camera. Let it cool down for a few minutes."
            }
        }
    }

    init() {
        readPermission()
        #if targetEnvironment(simulator)
        switch UserDefaults.standard.string(forKey: "pause") {
        case "warm": pause = .tooWarm
        case "call": pause = .inUse
        default: break
        }
        #endif
        let center = NotificationCenter.default
        center.addObserver(forName: AVCaptureSession.wasInterruptedNotification, object: engine.session, queue: .main) { [weak self] note in
            let code = note.userInfo?[AVCaptureSessionInterruptionReasonKey] as? Int
            MainActor.assumeIsolated { self?.pause = Self.pause(for: code.flatMap { AVCaptureSession.InterruptionReason(rawValue: $0) }) }
        }
        center.addObserver(forName: AVCaptureSession.interruptionEndedNotification, object: engine.session, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.pause = nil }
        }
    }

    static func pause(for reason: AVCaptureSession.InterruptionReason?) -> Pause? {
        switch reason {
        case .videoDeviceNotAvailableDueToSystemPressure: .tooWarm
        // Leaving the app stops the camera too. Nobody sees that, so it needs no message.
        case .videoDeviceNotAvailableInBackground, .audioDeviceInUseByAnotherClient, nil: nil
        default: .inUse
        }
    }

    func readPermission() {
        #if targetEnvironment(simulator)
        permission = UserDefaults.standard.string(forKey: "camera") == "refused" ? .refused : .allowed
        #else
        permission = switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: .allowed
        case .notDetermined: .unknown
        default: .refused
        }
        #endif
    }

    func ask() async {
        if permission == .unknown { _ = await AVCaptureDevice.requestAccess(for: .video) }
        readPermission()
    }

    func start() async {
        guard permission == .allowed else { return }
        await engine.start(front: front)
        ready = true
        #if !targetEnvironment(simulator)
        if !engine.session.isInterrupted { pause = nil }
        #endif
    }

    func stop() { engine.stop() }

    func swap() async {
        front.toggle()
        await engine.start(front: front)
    }

    func capture() async -> Data? { await engine.capture() }
}

/// Runs the capture session on its own queue, as Apple asks.
final class CameraEngine: NSObject, AVCapturePhotoCaptureDelegate, @unchecked Sendable {
    let session = AVCaptureSession()
    private let output = AVCapturePhotoOutput()
    private let queue = DispatchQueue(label: "camera")
    private var input: AVCaptureDeviceInput?
    private var rotation: AVCaptureDevice.RotationCoordinator?
    private var waiting: CheckedContinuation<Data?, Never>?
    private var pressure: NSKeyValueObservation?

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
        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: position),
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
            device.unlockForConfiguration()
        }
    }

    /// The photo file exactly as the camera made it. The outline is never part of it.
    func capture() async -> Data? {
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
