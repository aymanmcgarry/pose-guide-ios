import StoreKit
import SwiftUI

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var textSize
    @State private var paywall = false
    @State private var managing = false
    @State private var privacy = false
    @State private var note: String?

    var body: some View {
        @Bindable var model = model
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Headline("Settings", 34)
                    Spacer()
                    IconButton(icon: "xmark", label: "Close", fill: Color(hex: 0xE9EAF4)) { dismiss() }
                }.padding(.bottom, 18)
                if model.store.paid {
                    banner(.gold, .navy, "Every pose is open", planLine)
                } else {
                    Button { paywall = true } label: {
                        banner(.burgundy, .white, "Open every pose", model.store.product.map { String(localized: "\($0.displayPrice) a month") } ?? "A monthly plan")
                    }.buttonStyle(.plain)
                }
                if !model.store.paid, model.store.plan == .paymentProblem {
                    Text("Your last payment did not go through, so the paid poses are closed. You can fix it under Manage subscription.")
                        .font(.strong(16)).fixedSize(horizontal: false, vertical: true).padding(.top, 14)
                }
                row("Outline color") {
                    HStack(spacing: 4) {
                        ForEach(LineColor.allCases) { choice in
                            Button { model.lineColor = choice } label: {
                                Rectangle().fill(choice.color).frame(width: 30, height: 30)
                                    .overlay { Rectangle().stroke(Color.navy.opacity(0.35), lineWidth: 1) }
                                    .padding(5)
                                    .overlay { if model.lineColor == choice { Rectangle().strokeBorder(Color.navy, lineWidth: 3) } }
                                    .frame(width: 44, height: 44)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(choice.rawValue.capitalized.local)
                            .accessibilityAddTraits(model.lineColor == choice ? .isSelected : [])
                        }
                    }
                }.padding(.top, 10)
                row("Thick outline") { Toggle("Thick outline", isOn: $model.thickLine).labelsHidden().tint(.cobalt) }
                if model.store.paid || model.store.plan != .none {
                    Button { managing = true } label: { row("Manage subscription") { Image(systemName: "chevron.right") } }.buttonStyle(.plain)
                }
                Button { restore() } label: { row("Restore purchase") { Image(systemName: "arrow.clockwise") } }.buttonStyle(.plain)
                Button { privacy = true } label: { row("Privacy") { Image(systemName: "chevron.right") } }.buttonStyle(.plain)
                Link(destination: Web.help) { row("Help") { Image(systemName: "arrow.up.right") } }
                Link(destination: Web.terms) { row("Terms") { Image(systemName: "arrow.up.right") } }
                Text((note ?? "Your photos never leave this iPhone. We do not collect anything.").local)
                    .font(note == nil ? .plain(16) : .strong(16)).padding(.top, 22)
            }
            .padding(24)
        }
        .foregroundStyle(Color.navy)
        .background(Color.white.ignoresSafeArea())
        .preferredColorScheme(.light)
        .fullScreenCover(isPresented: $paywall) { PaywallView {} }
        .manageSubscriptionsSheet(isPresented: $managing)
        .sheet(isPresented: $privacy) { PrivacyView() }
    }

    private func banner(_ fill: Color, _ ink: Color, _ title: String, _ sub: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Headline(title, 28)
            Text(sub.local).font(.strong(16)).fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(ink)
        .multilineTextAlignment(.leading)
        .padding(18)
        .frame(maxWidth: .infinity, minHeight: 130, alignment: .leading)
        .background(alignment: .topTrailing) {
            // With very large text the words need the room.
            if !textSize.isAccessibilitySize {
                Figure(pose: model.catalog.poses[1], outfit: .at(0)).frame(height: 236).padding(.trailing, 24).padding(.top, 14)
            }
        }
        .background(fill)
        .clipped()
    }

    private func row(_ title: String, @ViewBuilder _ end: () -> some View) -> some View {
        VStack(spacing: 0) {
            // Side by side when it fits, one above the other when the text is very large.
            ViewThatFits(in: .horizontal) {
                HStack { Text(title.local).font(.strong(18)).lineLimit(1).fixedSize(); Spacer(); end() }
                VStack(alignment: .leading, spacing: 10) { Text(title.local).font(.strong(18)); end() }
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 12)
            }.frame(minHeight: 60)
            Rectangle().fill(Color.navy.opacity(0.14)).frame(height: 1)
        }.contentShape(Rectangle())
    }

    private var planLine: String {
        let day = { (date: Date) in date.formatted(MonthlyDrop.style.month(.wide).day()) }
        return switch model.store.plan {
        case .renews(let date): String(localized: "Renews \(day(date))")
        case .ends(let date): String(localized: "Cancelled. Open until \(day(date))")
        case .paymentProblem: "The last payment failed. Check it under Manage subscription."
        case .none, .ended: "Thank you"
        }
    }

    private func restore() {
        Task { note = await model.store.restore() ? "Your plan is back. Every pose is open." : "No running plan was found for this Apple Account." }
    }
}

struct PrivacyView: View {
    @Environment(\.dismiss) private var dismiss
    private let points = [
        ("We collect nothing", "There is no account, no ads, no tracking and no server. We never learn who you are or what you photograph."),
        ("Your photos stay on your iPhone", "The camera picture, your photos and your outlines are handled on this iPhone only. Nothing is uploaded."),
        ("What the app can see", "It can add new photos to your library but cannot look through it. When you copy a pose, it sees only the photo you choose, and keeps only the outline."),
        ("Buying", "Apple handles the payment. We never see your name, card or email address."),
    ]
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                HStack { Headline("Privacy", 34); Spacer(); IconButton(icon: "xmark", label: "Close", fill: Color(hex: 0xE9EAF4)) { dismiss() } }
                ForEach(points, id: \.0) { point in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(point.0.local).font(.strong(19)).accessibilityAddTraits(.isHeader)
                        Text(point.1.local).font(.plain(17)).lineSpacing(3)
                    }
                }
                Link(destination: Web.privacy) { Text("Read the full privacy policy").font(.strong(17)).underline().frame(minHeight: 44) }
            }.padding(24)
        }
        .foregroundStyle(Color.navy)
        .background(Color.white.ignoresSafeArea())
        .preferredColorScheme(.light)
    }
}
