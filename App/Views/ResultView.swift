import SwiftUI

struct ResultView: View {
    let shot: Shot
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var paywall = false
    @State private var leaving = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Image(uiImage: shot.image).resizable().scaledToFit()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.top, 14)
                .accessibilityLabel("Your photo")
            VStack(alignment: .leading, spacing: 10) {
                Headline(shot.saved ? "Nothing to fix" : "Not saved yet", 48)
                if shot.saved {
                    Text("Saved to Photos. No watermark.").font(.plain(17)).foregroundStyle(Color(hex: 0xD6EFE5))
                } else if shot.outcome == .failed {
                    Text("The photo could not be saved. Check that your iPhone has free space.").font(.plain(17))
                    Button { Task { await model.save(shot) } } label: {
                        Text("Try again").underline().frame(minHeight: 44).contentShape(Rectangle())
                    }.font(.strong(17))
                } else {
                    Text("Adding to Photos is turned off. You can still share this photo.").font(.plain(17))
                    Button {
                        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                    } label: { Text("Turn it on in Settings").underline().frame(minHeight: 44).contentShape(Rectangle()) }
                    .font(.strong(17))
                }
                HStack(spacing: 10) {
                    Button("Again") {
                        if model.shouldShowPrice(after: shot) { paywall = true } else if shot.outcome == .failed { leaving = true } else { close() }
                    }.buttonStyle(BlockButton(fill: .white, ink: .navy))
                    share.buttonStyle(BlockButton(fill: .navy, ink: .white)).frame(width: 136)
                }.padding(.top, 8)
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, 22).padding(.bottom, 12)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 24)
        .background(Color.emerald.ignoresSafeArea())
        .preferredColorScheme(.dark)
        .steadyText()
        .fullScreenCover(isPresented: $paywall) { PaywallView {} }
        .confirmationDialog("This photo is not saved.", isPresented: $leaving, titleVisibility: .visible) {
            Button("Delete photo", role: .destructive) { close() }
            Button("Keep it", role: .cancel) {}
        }
    }

    @ViewBuilder private var share: some View {
        if let file = shot.file { ShareLink(item: file) { Text("Share") } } else {
            let picture = Image(uiImage: shot.image)
            ShareLink(item: picture, preview: SharePreview("Your photo", image: picture)) { Text("Share") }
        }
    }

    private func close() {
        model.closeShot()
        dismiss()
    }
}
