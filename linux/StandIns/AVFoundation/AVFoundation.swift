@_exported import SwiftUI

public let AVCaptureSessionInterruptionReasonKey = "AVCaptureSessionInterruptionReasonKey"
public final class AVCaptureSession: NSObject, @unchecked Sendable {
    public var isInterrupted = false
    public static let wasInterruptedNotification = Notification.Name("wasInterrupted"), interruptionEndedNotification = Notification.Name("interruptionEnded")
    public enum InterruptionReason: Int {
        case videoDeviceNotAvailableInBackground = 1, audioDeviceInUseByAnotherClient, videoDeviceInUseByAnotherClient
        case videoDeviceNotAvailableWithMultipleForegroundApps, videoDeviceNotAvailableDueToSystemPressure
    }
}
public enum AVMediaType { case video, audio }
public enum AVCaptureDevice {
    public enum Status { case authorized, notDetermined, denied, restricted }
    nonisolated(unsafe) public static var status = Status.authorized
    nonisolated(unsafe) public static var answer = Status.authorized
    nonisolated(unsafe) public static var asked = 0
    public static func authorizationStatus(for type: AVMediaType) -> Status { type == .video ? status : .denied }
    public static func requestAccess(for type: AVMediaType) async -> Bool { asked += 1; status = answer; return answer == .authorized }
}
