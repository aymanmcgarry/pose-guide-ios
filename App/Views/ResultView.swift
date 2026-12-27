import StoreKit
import SwiftUI

struct ResultView: View {
    let shot: Shot
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.requestReview) private var requestReview
    @State private var paywall = false
    @State private var leaving = false
    @State private var swapping = false
    @State private var nobody = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Image(uiImage: shot.image).resizable().scaledToFit()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.top, 14)
                .accessibilityLabel("Your photo")
            VStack(alignment: .leading, spacing: 10) {
                Headline(nobody ? "Photo saved" : shot.saved ? "Nothing to fix" : shot.outcome == .asking ? "Ready to save" : "Not saved yet", 48)
                if shot.saved {
                    Text(nobody ? "No person was found in this photo, so there is no outline to swap." : "Saved to Photos. No watermark.").font(.plain(17)).foregroundStyle(Color(hex: 0xD6EFE5))
                } else if shot.outcome == .asking {
                    Text("Your iPhone asks next if the app may add photos. It cannot see your other photos.").font(.plain(17))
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
                if shot.outcome == .asking {
                    Button("Continue") { Task { await model.save(shot) } }
                        .buttonStyle(BlockButton(fill: .white, ink: .navy)).padding(.top, 8)
                } else {
                    if shot.canSwap, !nobody {
                        Button {
                            swapping = true
                            Task {
                                if await model.swapPlaces(after: shot) { dismiss() } else { nobody = true }
                                swapping = false
                            }
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Swap places")
                                Text("Your turn in the same spot").font(.plain(15))
                            }.multilineTextAlignment(.leading).padding(.vertical, 8)
                            Spacer()
                            Image(systemName: "arrow.left.arrow.right")
                        }
                        .buttonStyle(BlockButton(fill: .gold, ink: .navy))
                        .disabled(swapping)
                        .accessibilityLabel("Swap places")
                        .accessibilityHint("Makes an outline of the person in this photo, so they can take the same photo of you.")
                        .padding(.top, 8)
                    }
                    HStack(spacing: 10) {
                        Button("Again") {
                            // A photo that is not in Photos is never thrown away without asking.
                            if !shot.saved { leaving = true } else if model.shouldShowPrice(after: shot) { paywall = true } else { close() }
                        }.buttonStyle(BlockButton(fill: .white, ink: .navy))
                        share.buttonStyle(BlockButton(fill: .navy, ink: .white)).frame(width: 136)
                    }.padding(.top, shot.canSwap && !nobody ? 0 : 8)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, 22).padding(.bottom, 12)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 24)
        .belowWindowButtons()
        .background(Color.emerald.ignoresSafeArea())
        .preferredColorScheme(.dark)
        .steadyText()
        .fullScreenCover(isPresented: $paywall) { PaywallView {} }
        .task {
            // A moment to look at the photo first. Tapping Again before that leaves the question for the next photo.
            guard model.shouldAskRating(after: shot) else { return }
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled, !paywall else { return }
            model.askedRating = true
            requestReview()
        }
        .alert("This photo is not saved.", isPresented: $leaving) {
            Button("Delete photo", role: .destructive) { close() }
            Button("Keep it", role: .cancel) {}
        }
    }

    @ViewBuilder private var share: some View {
        if let file = shot.file { ShareLink(item: file) { shareWord } } else {
            let picture = Image(uiImage: shot.image)
            ShareLink(item: picture, preview: SharePreview("Your photo", image: picture)) { shareWord }
        }
    }

    /// One word, so it gets smaller instead of breaking in two.
    private var shareWord: some View { Text("Share").lineLimit(1).minimumScaleFactor(0.6) }

    private func close() {
        model.closeShot()
        dismiss()
    }
}
