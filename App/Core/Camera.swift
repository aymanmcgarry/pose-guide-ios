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
    private(set) var flash = false
    /// What this camera can do without losing quality, for example 0.5, 1 and 2.
    private(set) var zooms: [Double] = [1]
    private(set) var zoom = 1.0

    enum Pause {
        case inUse, tooWarm
        var message: String {
            switch self {
            case .inUse: "Another app or a call is using the camera. The camera comes back when that ends."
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
        permission = switch UserDefaults.standard.string(forKey: "camera") {
        case "refused": .refused
        case "new" where !asked: .unknown
        default: .allowed
        }
        #else
        permission = switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: .allowed
        case .notDetermined: .unknown
        default: .refused
        }
        #endif
    }

    #if targetEnvironment(simulator)
    /// `-camera new`: nobody has answered Apple's question yet. The simulator itself never asks it.
    private var asked = false
    #endif

    func ask() async {
        #if targetEnvironment(simulator)
        asked = true
        #else
        if permission == .unknown { _ = await AVCaptureDevice.requestAccess(for: .video) }
        #endif
        readPermission()
    }

    func start() async {
        guard permission == .allowed else { return }
        await engine.start(front: front)
        readZooms()
        ready = true
        #if !targetEnvironment(simulator)
        if !engine.session.isInterrupted { pause = nil }
        #endif
    }

    func stop() {
        engine.stop()
        ready = false
    }

    func swap() async {
        front.toggle()
        zoom = 1
        await engine.start(front: front)
        readZooms()
    }

    private func readZooms() {
        #if targetEnvironment(simulator)
        zooms = front ? [1] : [0.5, 1, 2]
        #else
        zooms = engine.zooms
        #endif
    }

    func nextZoom() {
        zoom = zooms.first { $0 > zoom } ?? zooms[0]
        engine.setZoom(zoom)
    }

    func toggleFlash() { flash.toggle() }

    func capture() async -> Data? { await engine.capture(flash: flash) }
}
