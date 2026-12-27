import SwiftUI

#if targetEnvironment(simulator)
/// The simulator has no camera, so it shows a drawn scene. This code is not part of the iPhone build.
struct SampleScene: View {
    let pose: Pose
    let placement: Placement
    /// Who was photographed before Swap places. Their friend then stands in the same spot, in other clothes.
    static var before: (pose: Pose, flipped: Bool)?

    var body: some View {
        GeometryReader { geo in
            let before = pose.isSwap ? Self.before : nil
            let who = before?.pose ?? pose
            let s = OutlineLayout.startScale(pose: who.size, in: geo.size, own: who.isOwn, whole: who.isSwap)
            ZStack(alignment: .bottom) {
                LinearGradient(colors: [Color(hex: 0x8FB7D9), Color(hex: 0xF3D9B8)], startPoint: .top, endPoint: .bottom)
                Rectangle().fill(Color(hex: 0xB98F6A)).frame(height: geo.size.height * 0.2)
                Figure(pose: who, outfit: .at(before == nil ? 1 : 2)).frame(width: who.w * s, height: who.h * s)
                    .scaleEffect(x: placement.flipped != (before?.flipped ?? false) ? -1 : 1).padding(.bottom, who.isSwap ? 0 : geo.size.height * 0.05)
            }
        }
    }

    /// Apple's person finder does not run in the simulator, so this gives the outline it would have found.
    static func traced(pose: Pose, placement: Placement, photo: UIImage) -> OutlineMaker.Result {
        let move = OutlineLayout.transform(pose: pose.size, in: photo.size, placement: Placement(flipped: placement.flipped), own: pose.isOwn, whole: pose.isSwap)
        return .init(photo: photo, path: SVGPath.parse(pose.outline).applying(move))
    }

    /// `-finds YES`: whatever photo is picked, there is somebody in it.
    @MainActor static func found() async -> OutlineMaker.Result? {
        guard UserDefaults.standard.bool(forKey: "finds"), let data = await photo(pose: PoseCatalog.shared.poses[1], placement: Placement()), let image = UIImage(data: data) else { return nil }
        return traced(pose: PoseCatalog.shared.poses[1], placement: Placement(), photo: image)
    }

    @MainActor static func photo(pose: Pose, placement: Placement) async -> Data? {
        if UserDefaults.standard.string(forKey: "photo") == "none" { return nil }
        let view = SampleScene(pose: pose, placement: Placement(flipped: placement.flipped)).frame(width: 900, height: 1200)
        return ImageRenderer(content: view).uiImage?.jpegData(compressionQuality: 0.95)
    }
}
#endif

#if DEBUG
/// `-fresh YES` starts like a new install, so every tap-through begins at the first open.
enum TestSetup {
    /// `-slow YES` keeps the App Store busy for a while, so a test can look at the screen in the meantime.
    static func wait() async { if UserDefaults.standard.bool(forKey: "slow") { try? await Task.sleep(for: .seconds(4)) } }

    static func clearIfAsked() {
        guard UserDefaults.standard.bool(forKey: "fresh"), let id = Bundle.main.bundleIdentifier else { return }
        UserDefaults.standard.removePersistentDomain(forName: id)
        try? FileManager.default.removeItem(at: OwnOutlines().file)
        WaitingPhoto().drop()
    }
}

/// Opens one screen straight away for screenshots: `-screen paywall`.
struct ScreenshotJump: View {
    @Environment(AppModel.self) private var model
    private let screen = UserDefaults.standard.string(forKey: "screen")
    @State private var open = false

    var body: some View {
        Color.clear.allowsHitTesting(false)
            .overlay(alignment: .bottom) { if UserDefaults.standard.bool(forKey: "lies") { lies } }
            .onAppear {
                guard let screen else { return }
                if !["welcome", "camera", "tips", "swap"].contains(screen) { open = true }
                #if targetEnvironment(simulator)
                if screen == "swap" { Task { await swap() } }
                #endif
                if screen.hasPrefix("paid") { model.store.setPaidForScreenshots() }
            }
            .fullScreenCover(isPresented: $open) { content }
    }

    #if targetEnvironment(simulator)
    private func swap() async {
        guard let data = await SampleScene.photo(pose: model.pose, placement: Placement()), let image = UIImage(data: data) else { return }
        _ = await model.swapPlaces(after: Shot(image: image, file: nil, outcome: .saved, data: data))
        // As it looks a few seconds later, when the line at the bottom has left.
        model.swapHint = false
    }
    #endif

    /// `-lies YES` tells a test where the outline lies and what the camera does.
    private var lies: some View {
        let p = model.placement
        return Text(verbatim: "\(Int(p.offset.width.rounded())) \(Int(p.offset.height.rounded())) \(Int((p.scale * 100).rounded())) \(p.flipped ? 1 : 0) \(model.camera.ready ? 1 : 0)")
            .font(.system(size: 6)).allowsHitTesting(false).accessibilityIdentifier("lies")
    }

    @ViewBuilder private var content: some View {
        switch screen {
        case "list": PoseListView()
        case "paidlist": PoseListView(justPaid: true, tapped: model.catalog.poses[11])
        case "new": PoseListView(tab: .new)
        case "paywall": PaywallView {}
        case "settings", "paidsettings": SettingsView()
        case "refused": RefusedView()
        case "privacy": PrivacyView()
        case "outlines": MyOutlinesView().onAppear { model.addOutlinesForScreenshots() }
        #if targetEnvironment(simulator)
        case "result": SampleResult(outcome: .saved)
        case "asking": SampleResult(outcome: .asking)
        case "own": SampleOwn()
        case "drawnown": DrawnOwn()
        #endif
        default: EmptyView()
        }
    }
}

#if targetEnvironment(simulator)
private struct SampleResult: View {
    let outcome: PhotoSaver.Outcome
    @Environment(AppModel.self) private var model
    @State private var shot: Shot?
    var body: some View {
        ZStack { if let shot { ResultView(shot: shot) } }
            .task {
                guard let data = await SampleScene.photo(pose: model.pose, placement: Placement()), let image = UIImage(data: data) else { return }
                let file = URL.temporaryDirectory.appending(path: "Photo.jpg")
                try? data.write(to: file)
                shot = Shot(image: image, file: file, outcome: outcome)
            }
    }
}

/// An outline from a drawn picture, for the App Store. No real person may appear there.
private struct DrawnOwn: View {
    @Environment(AppModel.self) private var model
    @State private var result: OutlineMaker.Result?
    var body: some View {
        ZStack { if let result { OwnOutlineView(result: result) { _ in } } }
            .task {
                guard let data = await SampleScene.photo(pose: model.pose, placement: Placement()), let image = UIImage(data: data) else { return }
                result = SampleScene.traced(pose: model.pose, placement: Placement(), photo: image)
            }
    }
}

private struct SampleOwn: View {
    @State private var result: OutlineMaker.Result?
    @State private var text = ""
    var body: some View {
        ZStack {
            Text(text)
            if let result { OwnOutlineView(result: result) { _ in } }
        }
        .task {
            // Uses the picture a test run placed in the app's folder, if there is one.
            let folder = ProcessInfo.processInfo.environment["SAMPLES"].map { URL(filePath: $0) } ?? .documentsDirectory
            do {
                let photo = try Data(contentsOf: folder.appending(path: "person.jpg"))
                guard let image = OutlineMaker.downsample(photo, to: 1600), let mask = CIImage(contentsOf: folder.appending(path: "person-mask.png")) else { throw OutlineError.unreadable }
                result = .init(photo: image, path: try OutlineMaker.trace(mask, size: image.size))
            } catch { text = "\(error)" }
        }
    }
}
#endif
#endif
