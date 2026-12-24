import SwiftUI

struct PaywallView: View {
    let bought: () -> Void
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var busy = false
    @State private var note: String?
    @State private var privacy = false
    static let terms = URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack { Spacer(); IconButton(icon: "xmark", label: "Close", fill: .white.opacity(0.16), ink: .white, round: true) { dismiss() } }
            HundredPoses().frame(maxWidth: .infinity, maxHeight: .infinity)
            VStack(alignment: .leading, spacing: 12) {
                Headline("10 are yours. 90 to go.", 42)
                Text("Open every pose, and make outlines from as many of your own photos as you like.").font(.plain(17))
                Button(action: buy) {
                    if busy { ProgressView().tint(Color.navy) } else {
                        Text("Open all 100")
                        Spacer()
                        Text(model.store.product.map { "\($0.displayPrice) once" } ?? (model.store.loading ? "" : "Try again"))
                    }
                }
                .buttonStyle(BlockButton(fill: .gold, ink: .navy)).disabled(busy)
                Text(note ?? "One payment, nothing renews. You get a license to use the poses, under the Terms below. The gold ones stay free.")
                    .font(note == nil ? .plain(14) : .strong(15))
                HStack {
                    link("Not now") { dismiss() }
                    Spacer()
                    link("Restore") { restore() }
                    Spacer()
                    link("Terms") { openURL(Self.terms) }
                    Spacer()
                    link("Privacy") { privacy = true }
                }
            }.fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 24)
        .background(Color.burgundy.ignoresSafeArea())
        .preferredColorScheme(.dark)
        .steadyText()
        .task { await model.store.loadProduct() }
        .onChange(of: model.store.paid) { _, now in if now { finish() } }
        .sheet(isPresented: $privacy) { PrivacyView() }
    }

    private func link(_ title: String, _ action: @escaping () -> Void) -> some View {
        Button(title, action: action).font(.strong(15)).buttonStyle(.plain).frame(minHeight: 44)
    }

    private func finish() { bought(); dismiss() }

    private func buy() {
        guard !busy else { return }
        busy = true
        note = nil
        Task {
            switch await model.store.buy() {
            case .bought, .cancelled: break
            case .waiting: note = "Waiting for approval. The poses open as soon as it is approved."
            case .failed:
                note = model.store.product == nil
                    ? "The App Store could not be reached. Check your connection and try again."
                    : "The purchase did not finish. If Apple shows a charge, tap Restore."
            }
            busy = false
        }
    }

    private func restore() {
        busy = true
        Task {
            if await !model.store.restore() { note = "No earlier purchase was found for this Apple Account." }
            busy = false
        }
    }
}

/// Every pose in the app, very small. Gold ones are free.
struct HundredPoses: View {
    var body: some View {
        Canvas { context, size in
            let cell = CGSize(width: size.width / 10, height: size.height / 10)
            for (i, pose) in PoseCatalog.shared.poses.enumerated() {
                let k = min(cell.width * 0.82 / pose.w, cell.height * 0.84 / max(pose.h, OutlineLayout.standingHeight))
                let x = CGFloat(i % 10) * cell.width + (cell.width - pose.w * k) / 2
                let y = CGFloat(i / 10 + 1) * cell.height - cell.height * 0.08 - pose.h * k
                let move = CGAffineTransform(translationX: x, y: y).scaledBy(x: k, y: k)
                context.fill(PathCache.shared.path(pose.outline).applying(move),
                             with: .color(pose.free ? .gold : Color(hex: 0xD9547F)), style: FillStyle(eoFill: true))
            }
        }
        .accessibilityElement()
        .accessibilityLabel("One hundred poses. Ten are free.")
    }
}
