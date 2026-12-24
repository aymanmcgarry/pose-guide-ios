import Foundation

/// Outlines made from the user's photos. Only the outline is kept, never the photo.
struct OwnOutlines {
    /// Goes up when the shape of the saved file changes. `load` must keep reading every older shape.
    /// 0: a plain list, before the first release. 1: the list with its version number beside it.
    static let version = 1

    private struct Saved: Codable {
        var outlines: [Pose]
        var version: Int
    }

    let file: URL

    init(file: URL = URL.applicationSupportDirectory.appending(path: "outlines.json")) { self.file = file }

    func load() -> [Pose] {
        guard let data = try? Data(contentsOf: file) else { return [] }
        if let saved = try? JSONDecoder().decode(Saved.self, from: data) { return saved.outlines }
        if let all = try? JSONDecoder().decode([Pose].self, from: data) { return all }
        // The file is damaged. Set a copy aside before anything is saved over it, and keep every outline that still reads.
        try? data.write(to: file.appendingPathExtension("damaged"), options: .atomic)
        return Self.salvage(data)
    }

    /// Reads the outlines one by one, skipping the broken ones. Works on a file that was cut short too.
    static func salvage(_ data: Data) -> [Pose] {
        var found: [Pose] = [], starts: [Int] = [], quoted = false, escaped = false
        let bytes = [UInt8](data)
        for (i, byte) in bytes.enumerated() {
            if quoted {
                if escaped { escaped = false } else if byte == UInt8(ascii: "\\") { escaped = true } else if byte == UInt8(ascii: "\"") { quoted = false }
                continue
            }
            switch byte {
            case UInt8(ascii: "\""): quoted = true
            case UInt8(ascii: "{"): starts.append(i)
            case UInt8(ascii: "}"):
                guard let start = starts.popLast() else { break }
                if let pose = try? JSONDecoder().decode(Pose.self, from: Data(bytes[start...i])) { found.append(pose) }
            default: break
            }
        }
        return found
    }

    func save(_ poses: [Pose]) throws {
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        try encoder.encode(Saved(outlines: poses, version: Self.version)).write(to: file, options: .atomic)
    }
}
