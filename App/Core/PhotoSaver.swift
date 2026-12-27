import Photos

enum PhotoSaver {
    enum Outcome { case asking, saved, refused, failed }
    #if DEBUG
    nonisolated(unsafe) private static var tried = false
    #endif

    /// True until the person has answered Apple's question about adding photos.
    static var mustAsk: Bool {
        #if DEBUG
        if UserDefaults.standard.string(forKey: "saving") != nil { return false }
        #endif
        return PHPhotoLibrary.authorizationStatus(for: .addOnly) == .notDetermined
    }

    /// Asks only for permission to add. The app can never read the user's photos.
    static func save(_ data: Data) async -> Outcome {
        #if DEBUG
        // "once": the second try has room.
        if let full = UserDefaults.standard.string(forKey: "saving"), full == "full" || !tried { tried = true; return .failed }
        #endif
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else { return .refused }
        do {
            try await PHPhotoLibrary.shared().performChanges {
                PHAssetCreationRequest.forAsset().addResource(with: .photo, data: data, options: nil)
            }
            return .saved
        } catch { return .failed }
    }
}
