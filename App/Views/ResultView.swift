import SwiftUI

struct ResultView: View {
    let shot: Shot
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Image(uiImage: shot.image).resizable().scaledToFit()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.top, 14)
                .accessibilityLabel("Your photo")
            VStack(alignment: .leading, spacing: 10) {
                Headline("Nothing to fix", 48)
                if shot.saved {
                    Text("Saved to Photos. No watermark.").font(.plain(17)).foregroundStyle(Color(hex: 0xD6EFE5))
                } else {
                    Text("Not saved, because adding to Photos is turned off. You can still share it.").font(.plain(17))
                    Button("Turn it on in Settings") {
                        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                    }.font(.strong(17)).underline().frame(minHeight: 44)
                }
                HStack(spacing: 10) {
                    Button("Again") { dismiss() }.buttonStyle(BlockButton(fill: .white, ink: .navy))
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
    }
}
