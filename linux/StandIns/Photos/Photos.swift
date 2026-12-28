@_exported import SwiftUI

public enum PHAccessLevel { case addOnly, readWrite }
public enum PHAuthorizationStatus { case notDetermined, restricted, denied, authorized, limited }
public enum PHAssetResourceType { case photo, video }

/// The tests decide what the person and the phone answer.
public final class PHPhotoLibrary: @unchecked Sendable {
    nonisolated(unsafe) public static var status = PHAuthorizationStatus.authorized
    nonisolated(unsafe) public static var full = false
    nonisolated(unsafe) public static var slow = false
    nonisolated(unsafe) public static var saved: [Data] = []
    nonisolated(unsafe) static var adding: [Data] = []
    public static func shared() -> PHPhotoLibrary { PHPhotoLibrary() }
    public static func authorizationStatus(for level: PHAccessLevel) -> PHAuthorizationStatus { level == .addOnly ? status : .denied }
    public static func requestAuthorization(for level: PHAccessLevel) async -> PHAuthorizationStatus {
        if slow { try? await Task.sleep(for: .milliseconds(30)) }
        return authorizationStatus(for: level)
    }
    public func performChanges(_ change: @escaping () -> Void) async throws {
        Self.adding = []
        change()
        if Self.full { throw CocoaError(.fileWriteOutOfSpace) }
        Self.saved += Self.adding
    }
}
public final class PHAssetCreationRequest {
    public static func forAsset() -> PHAssetCreationRequest { PHAssetCreationRequest() }
    public func addResource(with type: PHAssetResourceType, data: Data, options: Any?) { if type == .photo { PHPhotoLibrary.adding.append(data) } }
}
