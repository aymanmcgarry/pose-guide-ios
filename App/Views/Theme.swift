import SwiftUI

extension Color {
    init(hex: UInt32) {
        self.init(.sRGB, red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255)
    }
    static let cobalt = Color(hex: 0x1B3BFF)
    static let vermilion = Color(hex: 0xFF4A1C)
    static let emerald = Color(hex: 0x00704F)
    static let burgundy = Color(hex: 0x6D0F33)
    static let lilac = Color(hex: 0xCDBBFF)
    static let blush = Color(hex: 0xFFC4BB)
    static let gold = Color(hex: 0xFFB21A)
    static let navy = Color(hex: 0x0B0F2E)
    static let navyLight = Color(hex: 0x23284F)
}

extension Font {
    static func title(_ size: CGFloat) -> Font { face(0, size, 0.84, .largeTitle) }
    static func strong(_ size: CGFloat) -> Font { face(1, size, 0.92, .body) }
    static func plain(_ size: CGFloat) -> Font { face(2, size, 0.92, .body) }

    private static func face(_ weight: Int, _ size: CGFloat, _ smaller: CGFloat, _ style: TextStyle) -> Font {
        guard let other else { return .custom(["PSArchivo-ExtraBold", "PSArchivo-Bold", "PSArchivo-Medium"][weight], size: size, relativeTo: style) }
        return .custom(other[weight], size: size * smaller, relativeTo: style)
    }

    /// Archivo has no Japanese, Korean, Chinese or Arabic letters. The first three use Apple's own typefaces, and Arabic uses Alexandria,
    /// a little smaller because the letters fill more room.
    static let others = [
        "ja": ["HiraginoSans-W7", "HiraginoSans-W6", "HiraginoSans-W3"],
        "ko": ["AppleSDGothicNeo-Bold", "AppleSDGothicNeo-Bold", "AppleSDGothicNeo-Medium"],
        "zh-Hant": ["PingFangTC-Semibold", "PingFangTC-Semibold", "PingFangTC-Regular"],
        "ar": ["Alexandria-ExtraBold", "Alexandria-Bold", "Alexandria-Medium"],
    ]
    static let other = others[Bundle.main.preferredLocalizations.first ?? ""]
}

/// Every web address in the app. The app itself never goes online except for the App Store.
enum Web {
    static let privacy = URL(string: "https://jobcatcherapp.com/privacy/pose-stencil")!
    static let help = URL(string: "https://jobcatcherapp.com/support/pose-stencil")!
    static let feedback = URL(string: "https://jobcatcherapp.com/contact?app=pose-stencil")!
    static let terms = URL(string: "https://jobcatcherapp.com/terms")!
    /// Apple's own page with everybody's plans.
    static let plans = URL(string: "https://apps.apple.com/account/subscriptions")!
}

extension View {
    /// Screens built around one big picture grow their text only this far, so the buttons stay on screen.
    /// Settings and Privacy scroll, so they follow every text size.
    func steadyText() -> some View { dynamicTypeSize(...DynamicTypeSize.xxLarge) }

    /// On an iPad with iOS 26 or later the app sits in a window, and Apple's window buttons cover its top left corner.
    /// Every screen with something in that corner starts below them. Goes before the background, which still fills the window.
    func belowWindowButtons() -> some View { safeAreaPadding(.top, WindowButtons.height) }
}

enum WindowButtons {
    /// The model still says iPad when an iPhone app runs there.
    @MainActor static let height: CGFloat = {
        if #available(iOS 26, *), UIDevice.current.model.hasPrefix("iPad") { return 34 }
        return 0
    }()
}

struct Headline: View {
    let text: String
    let size: CGFloat
    init(_ text: String, _ size: CGFloat) { self.text = text; self.size = size }
    var body: some View {
        Text(text.local)
            .font(.title(size))
            .tracking(Font.other != nil ? 0 : -size * 0.03)
            .lineSpacing(Font.other != nil ? 0 : -size * 0.14)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }
}

/// The square-edged block button used across the app.
struct BlockButton: ButtonStyle {
    var fill: Color
    var ink: Color
    var spread = false
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var still

    func makeBody(configuration: Configuration) -> some View {
        HStack { configuration.label }
            .font(.strong(18))
            .foregroundStyle(ink)
            .padding(.horizontal, 20)
            .frame(maxWidth: .infinity, minHeight: 62)
            .background(fill)
            .opacity(enabled ? (configuration.isPressed ? 0.82 : 1) : 0.55)
            .scaleEffect(configuration.isPressed && !still ? 0.98 : 1)
            .animation(.easeOut(duration: 0.14), value: configuration.isPressed)
            .contentShape(Rectangle())
    }
}

struct IconButton: View {
    let icon: String
    let label: String
    var fill: Color = .clear
    var ink: Color = .navy
    var round = false
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(ink)
                .frame(width: 44, height: 44)
                .background(fill, in: RoundedRectangle(cornerRadius: round ? 22 : 0))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label.local)
    }
}

extension String {
    /// The same words in the language of the app. Used for text that is kept in a variable or in the pose files,
    /// which SwiftUI does not look up by itself.
    var local: String { Bundle.main.localizedString(forKey: self, value: nil, table: nil) }
}

extension View {
    /// Says what went wrong. iOS shows a message only on the screen in front, so every screen where something can go wrong has its own.
    func tells(_ problem: Binding<String?>, then: @escaping () -> Void = {}) -> some View {
        alert("Something went wrong", isPresented: Binding(get: { problem.wrappedValue != nil }, set: { if !$0 { problem.wrappedValue = nil } })) {
            Button("OK", role: .cancel, action: then)
        } message: { Text(problem.wrappedValue ?? "") }
    }
}
