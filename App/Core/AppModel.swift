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

@MainActor
@Observable
final class Shot: Identifiable {
    let image: UIImage
    /// The camera's own file, for sharing at full quality. Nil when the phone had no room for it.
    fileprivate(set) var file: URL?
    fileprivate(set) var outcome: PhotoSaver.Outcome
    fileprivate let data: Data
    var saved: Bool { outcome == .saved }
    /// The outline is upright, so a photo taken sideways cannot be swapped.
    var canSwap: Bool { saved && image.size.height > image.size.width }

    init(image: UIImage, file: URL?, outcome: PhotoSaver.Outcome, data: Data = Data()) {
        self.image = image
        self.file = file
        self.outcome = outcome
        self.data = data
    }
}

@MainActor
@Observable
final class AppModel {
    let store = Store()
    let camera = Camera()
    let catalog = PoseCatalog.shared
    private let ownFile: OwnOutlines
    private let waiting: WaitingPhoto
    private let defaults: UserDefaults

    private(set) var own: [Pose]
    private(set) var pose: Pose
    var placement = Placement()
    var shot: Shot?
    var countdown: Int?
    var problem: String?
    private(set) var capturing = false
    /// Says once what to do after swapping places.
    var swapHint = false
    private var saving = false
    private var countdownStart = Date.distantPast

    var started: Bool { didSet { defaults.set(started, forKey: "started") } }
    var hintDone: Bool { didSet { defaults.set(hintDone, forKey: "hintDone") } }
    /// The paid screen comes up by itself once ever. Opening it from a locked pose counts too.
    var sawPrice: Bool { didSet { defaults.set(sawPrice, forKey: "sawPrice") } }
    /// Apple's rating question comes up once, after the fifth saved photo.
    var askedRating: Bool { didSet { defaults.set(askedRating, forKey: "askedRating") } }
    private(set) var savedPhotos: Int { didSet { defaults.set(savedPhotos, forKey: "savedPhotos") } }
    var timer: Int { didSet { defaults.set(timer, forKey: "timer") } }
    var lineColor: LineColor { didSet { defaults.set(lineColor.rawValue, forKey: "lineColor") } }
    var thickLine: Bool { didSet { defaults.set(thickLine, forKey: "thickLine") } }
    /// Poses with a heart, the first one first. Kept on this iPhone only, and kept when a plan ends.
    private(set) var hearts: [String] { didSet { defaults.set(hearts, forKey: "hearts") } }
    private(set) var ownMade: Int { didSet { defaults.set(ownMade, forKey: "ownMade") } }

    /// Goes up when a saved choice changes its name or meaning, so an update knows what it is reading.
    static let settingsVersion = 1

    init(defaults: UserDefaults = .standard, ownFile: OwnOutlines = OwnOutlines(), waiting: WaitingPhoto = WaitingPhoto()) {
        self.defaults = defaults
        self.waiting = waiting
        defaults.set(Self.settingsVersion, forKey: "settingsVersion")
        self.ownFile = ownFile
        let saved = ownFile.load()
        own = saved
        started = defaults.bool(forKey: "started")
        hintDone = defaults.bool(forKey: "hintDone")
        sawPrice = defaults.bool(forKey: "sawPrice")
        askedRating = defaults.bool(forKey: "askedRating")
        savedPhotos = defaults.integer(forKey: "savedPhotos")
        timer = defaults.integer(forKey: "timer")
        lineColor = LineColor(rawValue: defaults.string(forKey: "lineColor") ?? "") ?? .orange
        thickLine = defaults.object(forKey: "thickLine") as? Bool ?? true
        ownMade = defaults.integer(forKey: "ownMade")
        hearts = defaults.stringArray(forKey: "hearts") ?? []
        let last = defaults.string(forKey: "pose")
        pose = (saved + PoseCatalog.shared.poses).first { $0.id == last } ?? PoseCatalog.shared.poses[0]
    }

    var access: Access { Access(paid: store.paid, ownOutlinesMade: ownMade) }

    /// The poses in the row under the camera: the user's own first, then the open ones with a heart, then the other open ones.
    var row: [Pose] {
        let loved = heartPoses.filter(access.canUse)
        return own + loved + poses.filter { access.canUse($0) && !loved.contains($0) }
    }

    var heartPoses: [Pose] { hearts.compactMap { id in poses.first { $0.id == id } } }
    func hasHeart(_ pose: Pose) -> Bool { hearts.contains(pose.id) }
    func toggleHeart(_ pose: Pose) {
        if hasHeart(pose) { hearts.removeAll { $0 == pose.id } } else { hearts.append(pose.id) }
    }
    func removeHearts() { hearts = [] }

    var poses: [Pose] { catalog.poses }

    /// After the first photo that was taken and saved, and only when Apple's price is there to show.
    func shouldShowPrice(after shot: Shot) -> Bool { shot.saved && !sawPrice && !store.paid && store.product != nil }

    /// Never on a photo that was not saved, and never on the one that brings up the paid screen.
    func shouldAskRating(after shot: Shot) -> Bool {
        shot.saved && savedPhotos >= 5 && !askedRating && !shouldShowPrice(after: shot)
    }

    func select(_ next: Pose) {
        pose = next
        placement = Placement()
        swapHint = false
        if !next.isSwap { defaults.set(next.id, forKey: "pose") }
    }

    /// After a refund, a paid pose must not stay on screen.
    func leaveLockedPose() { if !access.canUse(pose) { select(catalog.poses[0]) } }

    func nextPose() {
        let all = row
        let i = all.firstIndex(of: pose) ?? -1
        select(all[(i + 1) % all.count])
    }

    /// For a screen that lies over the camera: iOS shows a message only on the screen in front, so that screen has to show it.
    func takeProblem() -> String? {
        defer { problem = nil }
        return problem
    }

    /// The app came to the front or left it.
    func scene(_ now: ScenePhase) async {
        if now == .background {
            stopCountdown()
            camera.stop()
        }
        guard now == .active else { return }
        camera.readPermission()
        if started { await camera.start() }
        await store.refresh()
        leaveLockedPose()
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
        guard camera.pause == nil else { return }
        if countdown != nil {
            // The second half of a double tap must not stop the timer it just started.
            if Date.now.timeIntervalSince(countdownStart) > 0.5 { countdown = nil }
            return
        }
        guard !capturing else { return }
        capturing = true
        defer { capturing = false }
        countdownStart = .now
        // Follows the clock, so a slow phone does not stretch the seconds.
        let clock = ContinuousClock(), start = clock.now
        for left in stride(from: timer, to: 0, by: -1) {
            countdown = left
            UIAccessibility.post(notification: .announcement, argument: "\(left)")
            try? await clock.sleep(until: start + .seconds(timer - left + 1))
            // Stopped by hand, by leaving the app, or by a call or heat that took the camera.
            if countdown == nil || camera.pause != nil { return stopCountdown() }
        }
        countdown = nil
        #if targetEnvironment(simulator)
        let data = await SampleScene.photo(pose: pose, placement: placement)
        #else
        let data = await camera.capture()
        #endif
        guard let data, let image = OutlineMaker.downsample(data, to: 2000) else {
            problem = String(localized: "The photo was not taken. Please try again.")
            return
        }
        // Whoever takes a photo no longer needs the line about moving the outline.
        hintDone = true
        await show(image, data: data, file: waiting.keep(data))
    }

    private func show(_ image: UIImage, data: Data, file: URL?) async {
        // The photo comes first. Apple's question waits until the person has seen it and tapped Continue.
        let next = Shot(image: image, file: file, outcome: PhotoSaver.mustAsk ? .asking : .failed, data: data)
        if next.outcome != .asking { await save(next) }
        shot = next
    }

    func save(_ target: Shot) async {
        // A double tap must not put the photo in Photos twice.
        guard !saving, !target.saved else { return }
        saving = true
        defer { saving = false }
        target.outcome = await PhotoSaver.save(target.data)
        if target.saved { savedPhotos += 1 }
        if target.saved, let file = target.file { target.file = waiting.release(file) }
    }

    /// The app was closed before the last photo was saved, for example to turn the permission on. Finish that now.
    func finishWaitingPhoto() async {
        guard shot == nil, !capturing, let (data, file) = waiting.find() else { return }
        guard let image = OutlineMaker.downsample(data, to: 2000) else { return waiting.drop() }
        capturing = true
        defer { capturing = false }
        await show(image, data: data, file: file)
    }

    /// The person in the photo takes the phone, and gets an outline of themselves in the same spot to fit their friend into.
    /// The outline only lives until the next pose is chosen.
    func swapPlaces(after shot: Shot) async -> Bool {
        #if targetEnvironment(simulator)
        let nobody = UserDefaults.standard.bool(forKey: "nobody")
        let result: OutlineMaker.Result? = nobody ? nil : SampleScene.traced(pose: pose, placement: placement, photo: shot.image)
        if !pose.isSwap { SampleScene.before = (pose, placement.flipped) }
        #else
        let result = try? await OutlineMaker.make(from: shot.data)
        #endif
        guard let result else { return false }
        select(OutlineMaker.swapPose(from: result))
        swapHint = true
        closeShot()
        return true
    }

    func closeShot() {
        waiting.drop()
        shot = nil
    }

    /// A photo must not be taken by surprise after a call or a trip to another app.
    func stopCountdown() { countdown = nil }
}

#if DEBUG
extension AppModel {
    func addOutlinesForScreenshots() {
        guard own.isEmpty else { return }
        for pose in catalog.poses.prefix(3) { keep(.init(photo: UIImage(), path: SVGPath.parse(pose.outline))) }
        problem = nil
    }
}
#endif
