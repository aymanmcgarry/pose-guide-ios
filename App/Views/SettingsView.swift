import StoreKit
import SwiftUI

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var textSize
    @State private var paywall = false
    @State private var plan = PlanPage()
    @Environment(\.openURL) private var openURL
    @State private var privacy = false
    @State private var outlines = false
    @State private var clearing = false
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
                if model.store.closedByPayment {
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
                if !model.own.isEmpty {
                    Button { outlines = true } label: { row("My outlines") { Image(systemName: "chevron.forward") } }.buttonStyle(.plain)
                }
                if !model.heartPoses.isEmpty {
                    Menu {
                        ShareLink("Send the list", item: model.heartPoses.map(\.title.local).joined(separator: "\n"))
                        Button("Remove all hearts", systemImage: "heart.slash", role: .destructive) { clearing = true }
                    } label: { row("Hearts") { Text(model.heartPoses.count.formatted()).font(.strong(18)) } }.buttonStyle(.plain)
                        .accessibilityLabel("Hearts, \(model.heartPoses.count)")
                }
                if model.store.canManage {
                    Button { if plan.press() { openURL(Web.plans) } } label: { row("Manage subscription") { Image(systemName: "chevron.forward") } }.buttonStyle(.plain)
                }
                Button { restore() } label: { row("Restore purchase") { Image(systemName: "arrow.clockwise") } }.buttonStyle(.plain)
                Button { privacy = true } label: { row("Privacy") { Image(systemName: "chevron.forward") } }.buttonStyle(.plain)
                Link(destination: Web.help) { row("Help") { Image(systemName: "arrow.up.forward") } }
                Link(destination: Web.feedback) { row("Send feedback") { Image(systemName: "arrow.up.forward") } }
                Link(destination: Web.terms) { row("Terms") { Image(systemName: "arrow.up.forward") } }
                Text((note ?? "Your photos never leave this iPhone. We do not collect anything.").local)
                    .font(note == nil ? .plain(16) : .strong(16)).padding(.top, 22)
            }
            .padding(24)
        }
        .foregroundStyle(Color.navy)
        .belowWindowButtons()
        .background(Color.white.ignoresSafeArea())
        .preferredColorScheme(.light)
        .fullScreenCover(isPresented: $paywall) { PaywallView {} }
        .manageSubscriptionsSheet(isPresented: Self.noPlanPage ? .constant(false) : $plan.open)
        // Whoever cancelled on Apple's page sees it here at once, even when Apple's own news comes late.
        .onChange(of: plan.open) { Task { await model.store.refresh() } }
        .sheet(isPresented: $privacy) { PrivacyView() }
        .sheet(isPresented: $outlines) { MyOutlinesView() }
        .alert("Remove all hearts? They cannot be brought back.", isPresented: $clearing) {
            Button("Remove all hearts", role: .destructive) { model.removeHearts() }
            Button("Keep them", role: .cancel) {}
        }
    }

    private func banner(_ fill: Color, _ ink: Color, _ title: String, _ sub: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Headline(title, 28)
            Text(sub.local).font(.strong(16)).fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(ink)
        .multilineTextAlignment(.leading)
        .padding(18)
        // The words never run into the drawing.
        .padding(.trailing, textSize.isAccessibilitySize ? 0 : 86)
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

    /// Ordinary months, whichever calendar the iPhone shows, with names in the language of the app.
    /// The iPhone's own region decides the order and the digits when it speaks the same language, so Saudi Arabia gets its digits everywhere.
    private static let dates: Date.FormatStyle = {
        let app = Locale(identifier: Bundle.main.preferredLocalizations.first ?? "en"), phone = Locale.current
        return Date.FormatStyle(locale: phone.language.languageCode == app.language.languageCode ? phone : app, calendar: Calendar(identifier: .gregorian))
    }()

    private var planLine: String {
        model.store.planLine { $0.formatted(Self.dates.month(.wide).day()) }
    }

    #if DEBUG
    /// `-noPlanPage YES`: Apple's page does not come.
    private static let noPlanPage = UserDefaults.standard.bool(forKey: "noPlanPage")
    #else
    private static let noPlanPage = false
    #endif

    private func restore() {
        Task { note = await model.store.restore() ? "Your plan is back. Every pose is open." : "No running plan was found for this Apple Account." }
    }
}

/// Everything the user made, to send elsewhere or delete. Free, also after a plan has ended.
struct MyOutlinesView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var deleting: Pose?
    @State private var problem: String?

    var body: some View {
        let files = model.own.map(OutlineFile.init)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack { Headline("My outlines", 34); Spacer(); IconButton(icon: "xmark", label: "Close", fill: Color(hex: 0xE9EAF4)) { dismiss() } }
                Text("They are yours, with or without a plan. Each one is sent as an SVG picture file.")
                    .font(.plain(17)).fixedSize(horizontal: false, vertical: true).padding(.vertical, 16)
                if files.count > 1 {
                    ShareLink(items: files, preview: { SharePreview($0.pose.title) }) { Text("Send all of them") }
                        .buttonStyle(BlockButton(fill: .navy, ink: .white)).padding(.bottom, 12)
                }
                LazyVStack(spacing: 0) {
                    ForEach(files) { file in
                        HStack(spacing: 8) {
                            Figure(pose: file.pose, outfit: .at(0)).frame(width: 52, height: 76)
                            Text(file.pose.title).font(.strong(18)).padding(.leading, 8)
                            Spacer(minLength: 0)
                            ShareLink(item: file, preview: SharePreview(file.pose.title)) {
                                Image(systemName: "square.and.arrow.up").font(.system(size: 20, weight: .semibold)).frame(width: 44, height: 44)
                            }.accessibilityLabel("Send outline")
                            IconButton(icon: "trash", label: "Delete outline") { deleting = file.pose }
                        }.padding(.vertical, 10)
                        Rectangle().fill(Color.navy.opacity(0.14)).frame(height: 1)
                    }
                }
            }.padding(24)
        }
        .foregroundStyle(Color.navy)
        .belowWindowButtons()
        .background(Color.white.ignoresSafeArea())
        .preferredColorScheme(.light)
        .alert("Delete this outline? It cannot be brought back.", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
               presenting: deleting) { pose in
            Button("Delete outline", role: .destructive) {
                model.delete(pose)
                problem = model.takeProblem()
                if model.own.isEmpty, problem == nil { dismiss() }
            }
            Button("Keep it", role: .cancel) {}
        }
        .tells($problem)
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
        .belowWindowButtons()
        .background(Color.white.ignoresSafeArea())
        .preferredColorScheme(.light)
    }
}
