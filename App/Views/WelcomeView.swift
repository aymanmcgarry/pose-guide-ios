import SwiftUI

struct WelcomeView: View {
    @Environment(AppModel.self) private var model
    private let hero = PoseCatalog.shared.poses.first { $0.id == "hair" } ?? PoseCatalog.shared.poses[0]
    private let look = Outfit(card: .cobalt, title: .white, skin: Color(hex: 0xF2C3A2), top: .lilac, bottom: .white, top2: .lilac, bottom2: .white, shoes: .navy, hair: .navy)

    var body: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .bottom) {
                HStack(spacing: 0) { Color.vermilion; Color.cobalt }
                Figure(pose: hero, outfit: look).padding(.top, 62)
            }
            // The clock of a folded iPhone Duo sits at the right side, and the color goes on behind it.
            .ignoresSafeArea(edges: [.top, .horizontal])
            VStack(alignment: .leading, spacing: 14) {
                Headline("Stand like you mean it", 46)
                Text("Match the outline and shoot. 10 poses are free, with no account.")
                    .font(.plain(17)).foregroundStyle(Color(hex: 0xD5D8F5))
                Text("The outline sits on your camera, so your iPhone asks about the camera next.")
                    .font(.plain(17)).foregroundStyle(Color(hex: 0xD5D8F5))
                Button {
                    Task {
                        await model.camera.ask()
                        model.started = true
                    }
                } label: {
                    Text("Continue")
                    Spacer()
                    Image(systemName: "arrow.forward")
                }
                .buttonStyle(BlockButton(fill: .white, ink: .navy))
                .padding(.top, 6)
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 24).padding(.top, 34).padding(.bottom, 12)
            .fixedSize(horizontal: false, vertical: true)
        }
        .background(Color.navy.ignoresSafeArea())
        .preferredColorScheme(.dark)
        .steadyText()
    }
}

/// Shown only after the camera was refused. It is not a dead end.
struct RefusedView: View {
    @State private var browsing = false
    @Environment(\.openURL) private var openURL
    private let hero = PoseCatalog.shared.poses.first { $0.id == "chin" } ?? PoseCatalog.shared.poses[0]

    var body: some View {
        VStack(spacing: 0) {
            Figure(pose: hero, outfit: .at(3)).padding(.top, 24).frame(maxWidth: .infinity)
            VStack(alignment: .leading, spacing: 12) {
                Headline("The camera is turned off", 40)
                Text("The app needs it to show the outline over your friend.").font(.plain(17)).padding(.bottom, 4)
                Button("Turn it on in Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                }.buttonStyle(BlockButton(fill: .navy, ink: .white))
                Button("Browse poses instead") { browsing = true }.buttonStyle(BlockButton(fill: .white, ink: .navy))
            }
            .foregroundStyle(Color.navy)
            .padding(.horizontal, 24).padding(.top, 28).padding(.bottom, 12)
            .background(Color.blush.ignoresSafeArea())
            .fixedSize(horizontal: false, vertical: true)
        }
        .background(Color.gold.ignoresSafeArea())
        .steadyText()
        .fullScreenCover(isPresented: $browsing) { PoseListView() }
    }
}
