import Foundation

/// Outlines made from the user's photos. Only the outline is kept, never the photo.
struct OwnOutlines {
    let file: URL

    init(file: URL = URL.applicationSupportDirectory.appending(path: "outlines.json")) { self.file = file }

    func load() -> [Pose] {
        guard let data = try? Data(contentsOf: file) else { return [] }
        return (try? JSONDecoder().decode([Pose].self, from: data)) ?? []
    }

    func save(_ poses: [Pose]) throws {
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(poses).write(to: file, options: .atomic)
    }
}
