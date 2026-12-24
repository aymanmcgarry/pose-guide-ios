import SwiftUI

struct ResultView: View {
    let shot: Shot
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var paywall = false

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
                } else {
                    Text("Adding to Photos is turned off. You can still share this photo.").font(.plain(17))
                    Button {
                        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                    } label: { Text("Turn it on in Settings").underline().frame(minHeight: 44).contentShape(Rectangle()) }
                    .font(.strong(17))
                }
                HStack(spacing: 10) {
                    Button("Again") { if model.shouldShowPrice(after: shot) { paywall = true } else { dismiss() } }.buttonStyle(BlockButton(fill: .white, ink: .navy))
                    ShareLink(item: shot.file) { Text("Share") }.buttonStyle(BlockButton(fill: .navy, ink: .white)).frame(width: 136)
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
    }
}
