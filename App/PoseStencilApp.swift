import SwiftUI

@main
struct PoseStencilApp: App {
    @State private var model = Self.firstModel()

    private static func firstModel() -> AppModel {
        #if DEBUG
        TestSetup.clearIfAsked()
        #endif
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "outlinesFull") { return AppModel(ownFile: OwnOutlines(file: URL(filePath: "/dev/null/x/outlines.json"))) }
        #endif
        return AppModel()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .onAppear { model.store.start() }
        }
    }
}

struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var phase

    var body: some View {
        @Bindable var model = model
        Group {
            if !model.started || model.camera.permission == .unknown {
                WelcomeView()
            } else if model.camera.permission == .refused {
                RefusedView()
            } else {
                CameraScreen()
            }
        }
        .onChange(of: phase) { _, now in
            Task { await model.scene(now) }
        }
        // A refund or the end of a plan can arrive while the app is open.
        .onChange(of: model.store.paid) { _, paid in if !paid { model.leaveLockedPose() } }
        .tells($model.problem)
        #if DEBUG
        .overlay { ScreenshotJump() }
        #endif
    }
}
