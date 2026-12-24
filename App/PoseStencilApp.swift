import SwiftUI

@main
struct PoseStencilApp: App {
    @State private var model = Self.firstModel()

    private static func firstModel() -> AppModel {
        #if DEBUG
        TestSetup.clearIfAsked()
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
            guard now == .active else { return }
            model.camera.readPermission()
            model.readDate()
            Task {
                await model.store.refresh()
                model.leaveLockedPose()
            }
        }
        // A refund or the end of a plan can arrive while the app is open.
        .onChange(of: model.store.paid) { _, paid in if !paid { model.leaveLockedPose() } }
        .alert("Something went wrong", isPresented: Binding(get: { model.problem != nil }, set: { if !$0 { model.problem = nil } })) {
            Button("OK", role: .cancel) {}
        } message: { Text(model.problem ?? "") }
        #if DEBUG
        .overlay { ScreenshotJump() }
        #endif
    }
}
