import Foundation

/// The photo just taken, kept until it is safely in Photos. If the app is closed first, it is there at the next start.
struct WaitingPhoto {
    var folder = URL.applicationSupportDirectory.appending(path: "Waiting")

    /// Nil when the phone has no room for it.
    func keep(_ data: Data) -> URL? {
        drop()
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            // A photo on its way to Photos does not belong in the user's backup.
            var place = folder, values = URLResourceValues()
            values.isExcludedFromBackup = true
            try? place.setResourceValues(values)
            let file = folder.appending(path: data.starts(with: [0xFF, 0xD8]) ? "Photo.jpg" : "Photo.heic")
            try data.write(to: file, options: .atomic)
            return file
        } catch { return nil }
    }

    func find() -> (data: Data, file: URL)? {
        for name in ["Photo.heic", "Photo.jpg"] {
            let file = folder.appending(path: name)
            if let data = try? Data(contentsOf: file) { return (data, file) }
        }
        return nil
    }

    /// The photo is in Photos now. Moves it to the temporary folder, where Share still finds it.
    func release(_ file: URL) -> URL {
        let next = URL.temporaryDirectory.appending(path: file.lastPathComponent)
        try? FileManager.default.removeItem(at: next)
        do { try FileManager.default.moveItem(at: file, to: next) } catch { return file }
        return next
    }

    func drop() { try? FileManager.default.removeItem(at: folder) }
}
