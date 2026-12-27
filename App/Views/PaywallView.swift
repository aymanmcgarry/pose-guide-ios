import SwiftUI

struct PaywallView: View {
    let bought: () -> Void
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var busy = false
    @State private var note: String?
    @State private var privacy = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack { Spacer(); IconButton(icon: "xmark", label: "Close", fill: .white.opacity(0.16), ink: .white, round: true) { dismiss() } }
            // On a small screen with large text the drawing gives way, and the words scroll if they must.
            ViewThatFits(in: .vertical) {
                VStack(spacing: 14) {
                    HundredPoses(newest: newest).frame(maxWidth: .infinity, minHeight: 110, maxHeight: .infinity)
                    words
                }
                ScrollView { words }
            }
            links
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 24)
        .background(Color.burgundy.ignoresSafeArea())
        .preferredColorScheme(.dark)
        .steadyText()
        .onAppear { model.sawPrice = true }
        .task { await model.store.loadProduct() }
        .onChange(of: model.store.paid) { _, now in if now { finish() } }
        .sheet(isPresented: $privacy) { PrivacyView() }
    }

    private var newest: [Pose] { model.catalog.sets.last?.poses ?? [] }

    private var words: some View {
        VStack(alignment: .leading, spacing: 10) {
            Headline("Always know how to stand", 36)
            Text(offer).font(.plain(17))
            price.padding(.top, 4)
            Button(action: buy) {
                if busy { ProgressView().tint(Color.navy) } else {
                    Text(model.store.product.map { String(localized: "Subscribe for \($0.displayPrice) a month") } ?? "Try again".local)
                        .multilineTextAlignment(.leading)
                    Spacer()
                    Image(systemName: model.store.product == nil ? "arrow.clockwise" : "arrow.forward")
                }
            }
            .buttonStyle(BlockButton(fill: .gold, ink: .navy)).disabled(busy)
            Text((note ?? "Cancel any time in Settings. The 10 gold poses stay free.").local)
                .font(note == nil ? .plain(14) : .strong(15))
        }.fixedSize(horizontal: false, vertical: true)
    }

    private var offer: String {
        let locked = model.poses.filter { !$0.free }.count
        return String(localized: "Opens \(locked) more poses now, 10 new ones in an update every month, and outlines from as many of your own photos as you like.")
    }

    /// The price is Apple's own text, in the buyer's currency.
    private var price: some View {
        VStack(alignment: .leading, spacing: 2) {
            if let product = model.store.product {
                Text("All poses, monthly plan").font(.strong(16))
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(product.displayPrice).font(.title(40)).tracking(Font.other != nil ? 0 : -1)
                    Text("a month").font(.strong(20))
                }
                Text("Renews every month until you cancel.").font(.plain(15))
            } else {
                Text(model.store.loading ? "Getting the price" : "The price did not load").font(.strong(20))
            }
        }.accessibilityElement(children: .combine)
    }

    /// Long words get smaller letters, and then a second row. They are never broken in two.
    private var links: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 0) { firstLinks(15); Spacer(minLength: 12); lastLinks(15) }
            HStack(spacing: 0) { firstLinks(13); Spacer(minLength: 12); lastLinks(13) }
            VStack(spacing: 0) {
                HStack(spacing: 0) { firstLinks(15) }
                HStack(spacing: 0) { lastLinks(15) }
            }
        }
    }

    @ViewBuilder private func firstLinks(_ size: CGFloat) -> some View {
        link("Not now", size) { dismiss() }
        Spacer(minLength: 12)
        link("Restore", size) { restore() }
    }
    @ViewBuilder private func lastLinks(_ size: CGFloat) -> some View {
        link("Terms", size) { openURL(Web.terms) }
        Spacer(minLength: 12)
        link("Privacy", size) { privacy = true }
    }

    private func link(_ title: String, _ size: CGFloat, _ action: @escaping () -> Void) -> some View {
        Button(action: action) { Text(title.local).lineLimit(1).fixedSize().frame(minWidth: 44, minHeight: 44).contentShape(Rectangle()) }
            .font(.strong(size)).buttonStyle(.plain)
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
            if await !model.store.restore() { note = "No running plan was found for this Apple Account." }
            busy = false
        }
    }
}

/// The first hundred poses, very small. Gold ones are free. The white row is the newest ten.
struct HundredPoses: View {
    var newest: [Pose] = []
    var body: some View {
        Canvas { context, size in
            let all = PoseCatalog.shared.poses + newest
            let cell = CGSize(width: size.width / 10, height: size.height / CGFloat((all.count + 9) / 10))
            for (i, pose) in all.enumerated() {
                let k = min(cell.width * 0.82 / pose.w, cell.height * 0.84 / max(pose.h, OutlineLayout.standingHeight))
                let x = CGFloat(i % 10) * cell.width + (cell.width - pose.w * k) / 2
                let y = CGFloat(i / 10 + 1) * cell.height - cell.height * 0.08 - pose.h * k
                let move = CGAffineTransform(translationX: x, y: y).scaledBy(x: k, y: k)
                context.fill(PathCache.shared.path(pose.outline).applying(move),
                             with: .color(i >= 100 ? .white : pose.free ? .gold : Color(hex: 0xD9547F)), style: FillStyle(eoFill: true))
            }
        }
        .accessibilityElement()
        .accessibilityLabel("Every pose. Ten of them are free.")
    }
}
