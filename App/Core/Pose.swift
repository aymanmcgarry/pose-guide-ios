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

    var isOwn: Bool { group == nil }
    var size: CGSize { CGSize(width: w, height: h) }

    static func == (a: Pose, b: Pose) -> Bool { a.id == b.id }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }
}

/// Ten poses that open on the first day of a month.
struct MonthlyDrop: Decodable, Identifiable {
    let month: String
    let theme: String
    let poses: [Pose]
    var id: String { month }

    /// The first day of the month, by the calendar on this iPhone.
    var opens: Date {
        let parts = month.split(separator: "-").compactMap { Int($0) }
        return Self.calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: 1)) ?? .distantFuture
    }
    var monthName: String { opens.formatted(Self.style.month(.wide)) }
    var firstDay: String { opens.formatted(Self.style.month(.wide).day()) }

    /// Months are always the ordinary ones, whichever calendar the iPhone shows, with names in the language of the app.
    static let calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = .current
        return c
    }()
    static let style = Date.FormatStyle(locale: Locale(identifier: Bundle.main.preferredLocalizations.first ?? "en"), calendar: calendar)
}

/// The 100 poses everyone starts with, in the order they are shown, and the ones that arrive month by month.
struct PoseCatalog {
    let poses: [Pose]
    let drops: [MonthlyDrop]
    static let freeCount = 10

    static let shared: PoseCatalog = {
        guard let url = Bundle.main.url(forResource: "poses", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let poses = try? JSONDecoder().decode([Pose].self, from: data)
        else { fatalError("poses.json is missing or damaged") }
        let monthly = Bundle.main.url(forResource: "monthly", withExtension: "json").flatMap { try? Data(contentsOf: $0) }
        let drops = monthly.flatMap { try? JSONDecoder().decode([MonthlyDrop].self, from: $0) } ?? []
        return PoseCatalog(poses: poses, drops: drops.sorted { $0.month < $1.month })
    }()

    func released(on day: Date) -> [MonthlyDrop] { drops.filter { $0.opens <= day } }
    func coming(after day: Date) -> [MonthlyDrop] { drops.filter { $0.opens > day } }
    /// Everything that is out on this day.
    func poses(on day: Date) -> [Pose] { poses + released(on: day).flatMap(\.poses) }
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
