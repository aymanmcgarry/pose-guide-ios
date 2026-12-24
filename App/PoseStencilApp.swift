import SwiftUI

@main
struct PoseStencilApp: App {
    @State private var model = AppModel()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .dynamicTypeSize(...DynamicTypeSize.xxLarge)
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
            Task {
                await model.store.refresh()
                model.leaveLockedPose()
            }
        }
        .alert("Something went wrong", isPresented: Binding(get: { model.problem != nil }, set: { if !$0 { model.problem = nil } })) {
            Button("OK", role: .cancel) {}
        } message: { Text(model.problem ?? "") }
        #if DEBUG
        .overlay { ScreenshotJump() }
        #endif
    }
}
