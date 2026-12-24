import Photos

enum PhotoSaver {
    enum Outcome { case saved, refused, failed }

    /// Asks only for permission to add. The app can never read the user's photos.
    static func save(_ data: Data) async -> Outcome {
        #if DEBUG
        if UserDefaults.standard.string(forKey: "saving") == "full" { return .failed }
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
