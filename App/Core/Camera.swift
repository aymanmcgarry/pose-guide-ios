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
    let engine = CameraEngine()

    init() { readPermission() }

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

    func start(front: Bool) async {
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            queue.async {
                self.configure(front: front)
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
        queue.async {
            self.waiting?.resume(returning: data)
            self.waiting = nil
        }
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
