import Foundation

/// Outlines made from the user's photos. Only the outline is kept, never the photo.
struct OwnOutlines {
    let file: URL

    init(file: URL = URL.applicationSupportDirectory.appending(path: "outlines.json")) { self.file = file }

    func load() -> [Pose] {
        guard let data = try? Data(contentsOf: file) else { return [] }
        if let all = try? JSONDecoder().decode([Pose].self, from: data) { return all }
        // The file is damaged. Set a copy aside before anything is saved over it, and keep every outline that still reads.
        try? data.write(to: file.appendingPathExtension("damaged"), options: .atomic)
        return Self.salvage(data)
    }

    /// Reads the outlines one by one, skipping the broken ones. Works on a file that was cut short too.
    static func salvage(_ data: Data) -> [Pose] {
        var found: [Pose] = [], depth = 0, start = 0, quoted = false, escaped = false
        let bytes = [UInt8](data)
        for (i, byte) in bytes.enumerated() {
            if quoted {
                if escaped { escaped = false } else if byte == UInt8(ascii: "\\") { escaped = true } else if byte == UInt8(ascii: "\"") { quoted = false }
                continue
            }
            switch byte {
            case UInt8(ascii: "\""): quoted = true
            case UInt8(ascii: "{"):
                if depth == 0 { start = i }
                depth += 1
            case UInt8(ascii: "}") where depth > 0:
                depth -= 1
                if depth == 0, let pose = try? JSONDecoder().decode(Pose.self, from: Data(bytes[start...i])) { found.append(pose) }
            default: break
            }
        }
        return found
    }

    func save(_ poses: [Pose]) throws {
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(poses).write(to: file, options: .atomic)
    }
}
