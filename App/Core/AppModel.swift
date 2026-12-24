import SwiftUI

enum LineColor: String, CaseIterable, Identifiable {
    case orange, gold, blue, white
    var id: String { rawValue }
    var color: Color {
        switch self {
        case .orange: .vermilion
        case .gold: .gold
        case .blue: .cobalt
        case .white: .white
        }
    }
    /// The thin edge that keeps the line visible on any background.
    var edge: Color { self == .white || self == .gold ? .navy : .white }
}

struct Shot: Identifiable {
    let id = UUID()
    let image: UIImage
    let file: URL
    var saved: Bool
}

@MainActor
@Observable
final class AppModel {
    let store = Store()
    let camera = Camera()
    let catalog = PoseCatalog.shared
    private let ownFile: OwnOutlines
    private let defaults: UserDefaults

    private(set) var own: [Pose]
    private(set) var pose: Pose
    var placement = Placement()
    var shot: Shot?
    var countdown: Int?
    var problem: String?
    private(set) var capturing = false
    /// Read again each time the app comes forward, so a new month opens without a restart.
    private(set) var today = AppModel.now()
    private var countdownStart = Date.distantPast

    var started: Bool { didSet { defaults.set(started, forKey: "started") } }
    var hintDone: Bool { didSet { defaults.set(hintDone, forKey: "hintDone") } }
    /// The paid screen comes up by itself once ever. Opening it from a locked pose counts too.
    var sawPrice: Bool { didSet { defaults.set(sawPrice, forKey: "sawPrice") } }
    var timer: Int { didSet { defaults.set(timer, forKey: "timer") } }
    var lineColor: LineColor { didSet { defaults.set(lineColor.rawValue, forKey: "lineColor") } }
    var thickLine: Bool { didSet { defaults.set(thickLine, forKey: "thickLine") } }
    private(set) var ownMade: Int { didSet { defaults.set(ownMade, forKey: "ownMade") } }

    init(defaults: UserDefaults = .standard, ownFile: OwnOutlines = OwnOutlines()) {
        self.defaults = defaults
        self.ownFile = ownFile
        let saved = ownFile.load()
        own = saved
        started = defaults.bool(forKey: "started")
        hintDone = defaults.bool(forKey: "hintDone")
        sawPrice = defaults.bool(forKey: "sawPrice")
        timer = defaults.integer(forKey: "timer")
        lineColor = LineColor(rawValue: defaults.string(forKey: "lineColor") ?? "") ?? .orange
        thickLine = defaults.object(forKey: "thickLine") as? Bool ?? true
        ownMade = defaults.integer(forKey: "ownMade")
        let last = defaults.string(forKey: "pose")
        pose = (saved + PoseCatalog.shared.poses(on: Self.now())).first { $0.id == last } ?? PoseCatalog.shared.poses[0]
    }

    var access: Access { Access(paid: store.paid, ownOutlinesMade: ownMade) }

    /// The poses in the row under the camera: the user's own first, then every open one.
    var row: [Pose] { own + poses.filter(access.canUse) }

    var poses: [Pose] { catalog.poses(on: today) }
    var released: [MonthlyDrop] { catalog.released(on: today) }
    var coming: [MonthlyDrop] { catalog.coming(after: today) }
    /// The paid screen promises new poses only while some are still on their way.
    var morePosesComing: Bool { !coming.isEmpty }

    /// After the first photo that was taken and saved, and only when Apple's price is there to show.
    func shouldShowPrice(after shot: Shot) -> Bool { shot.saved && !sawPrice && !store.paid && store.product != nil }

    func readDate() { today = Self.now() }

    static func now() -> Date {
        #if DEBUG
        if let text = UserDefaults.standard.string(forKey: "today"), let day = try? Date(text + "T12:00:00Z", strategy: .iso8601) { return day }
        #endif
        return .now
    }

    func select(_ next: Pose) {
        pose = next
        placement = Placement()
        defaults.set(next.id, forKey: "pose")
    }

    /// After a refund, a paid pose must not stay on screen.
    func leaveLockedPose() { if !access.canUse(pose) { select(catalog.poses[0]) } }

    func nextPose() {
        let all = row
        let i = all.firstIndex(of: pose) ?? -1
        select(all[(i + 1) % all.count])
    }

    func keep(_ result: OutlineMaker.Result) {
        let made = OutlineMaker.pose(from: result, number: ownMade + 1)
        own.insert(made, at: 0)
        ownMade += 1
        saveOwn()
        select(made)
    }

    func delete(_ target: Pose) {
        own.removeAll { $0.id == target.id }
        saveOwn()
        if pose == target { select(catalog.poses[0]) }
    }

    private func saveOwn() {
        do { try ownFile.save(own) } catch { problem = String(localized: "Your outline could not be saved. Check that your iPhone has free space.") }
    }

    func press() async {
        if countdown != nil {
            // The second half of a double tap must not stop the timer it just started.
            if Date.now.timeIntervalSince(countdownStart) > 0.5 { countdown = nil }
            return
        }
        guard !capturing else { return }
        capturing = true
        defer { capturing = false }
        if timer > 0 {
            countdownStart = .now
            for left in stride(from: timer, to: 0, by: -1) {
                countdown = left
                UIAccessibility.post(notification: .announcement, argument: "\(left)")
                try? await Task.sleep(for: .seconds(1))
                if countdown == nil { return }
            }
            countdown = nil
        }
        #if targetEnvironment(simulator)
        let data = await SampleScene.photo(pose: pose, placement: placement)
        #else
        let data = await camera.capture()
        #endif
        guard let data, let image = OutlineMaker.downsample(data, to: 2000) else {
            problem = String(localized: "The photo was not taken. Please try again.")
            return
        }
        // The camera's own file is shared too, at full quality.
        let file = URL.temporaryDirectory.appending(path: Self.isJPEG(data) ? "Photo.jpg" : "Photo.heic")
        try? data.write(to: file, options: .atomic)
        let saved = await PhotoSaver.save(data)
        shot = Shot(image: image, file: file, saved: saved)
    }

    private static func isJPEG(_ data: Data) -> Bool { data.starts(with: [0xFF, 0xD8]) }
}
