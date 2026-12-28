import SwiftUI

enum PoseGroup: String, Codable, CaseIterable, Identifiable {
    case standing, sitting, moving, two
    var id: String { rawValue }
    var title: String {
        switch self {
        case .standing: "Standing"
        case .sitting: "Sitting"
        case .moving: "Moving"
        case .two: "Two"
        }
    }
}

/// One pose. Built-in poses also carry colored parts. A pose made from the user's photo has only the outline.
struct Pose: Codable, Identifiable, Hashable {
    let id: String
    let title: String
    let group: PoseGroup?
    let free: Bool
    let w: Double
    let h: Double
    let outline: String
    var top: String?
    var bottom: String?
    var top2: String?
    var bottom2: String?
    var shoes: String?
    var hair: String?
    /// Which of the short tips go with this pose.
    var tips: [Tip]?

    var isOwn: Bool { group == nil }
    /// Made from the photo that was just taken, for the other person's turn. Never kept.
    var isSwap: Bool { id == "swap" }
    var size: CGSize { CGSize(width: w, height: h) }

    static func == (a: Pose, b: Pose) -> Bool { a.id == b.id }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }
}

/// Ten poses that arrived together in one update of the app.
struct PoseSet: Decodable, Identifiable {
    let theme: String
    let poses: [Pose]
    var id: String { theme }
}

/// The first 100 poses, in the order they are shown, and the sets that later updates added, oldest first.
struct PoseCatalog {
    let first: [Pose]
    let sets: [PoseSet]
    var poses: [Pose] { first + sets.flatMap(\.poses) }

    static let shared = inside(.main)

    /// `poses.json`, and `added.json` from the first update on.
    static func inside(_ app: Bundle) -> PoseCatalog {
        guard let url = app.url(forResource: "poses", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let poses = try? JSONDecoder().decode([Pose].self, from: data)
        else { fatalError("poses.json is missing or damaged") }
        #if DEBUG
        // Tests show the app the way it looks after the next updates.
        if let folder = ProcessInfo.processInfo.environment["NEXT_POSES"] { return PoseCatalog(first: poses, sets: sets(in: URL(filePath: folder))) }
        #endif
        let added = app.url(forResource: "added", withExtension: "json").flatMap { try? Data(contentsOf: $0) }
        return PoseCatalog(first: poses, sets: added.flatMap { try? JSONDecoder().decode([PoseSet].self, from: $0) } ?? [])
    }

    #if DEBUG
    static func sets(in folder: URL) -> [PoseSet] {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        return files.filter { $0.pathExtension == "json" }.sorted { $0.lastPathComponent < $1.lastPathComponent }
            .compactMap { try? JSONDecoder().decode(PoseSet.self, from: Data(contentsOf: $0)) }
    }
    #endif
}

/// Parsed paths are kept, so scrolling the list stays smooth.
@MainActor
final class PathCache {
    static let shared = PathCache()
    private var store: [String: Path] = [:]

    /// The line to draw over the camera. Gaps too small to be useful are left out, so the line stays clean.
    func line(_ text: String) -> Path {
        let key = "line" + text
        if let hit = store[key] { return hit }
        let loops = text.split(separator: "M").map { SVGPath.parse("M" + $0) }
            .sorted { Self.reach($0) > Self.reach($1) }
        var made = Path()
        for (i, loop) in loops.enumerated() {
            // A small loop inside a bigger one is a gap. A small loop on its own is a foot or a hand, so it stays.
            let edge = loop.cgPath.currentPoint
            let isGap = loops[..<i].contains { $0.contains(edge) }
            if !isGap || Self.reach(loop) > Self.smallestGap { made.addPath(loop) }
        }
        store[key] = made
        return made
    }
    static let smallestGap: CGFloat = 130
    private static func reach(_ path: Path) -> CGFloat { max(path.boundingRect.width, path.boundingRect.height) }

    func path(_ text: String) -> Path {
        if let hit = store[text] { return hit }
        let made = SVGPath.parse(text)
        store[text] = made
        return made
    }
}
