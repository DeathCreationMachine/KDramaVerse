import SwiftUI
import UIKit

/// KDramaVerse design tokens. One direction: warm paper on indigo ink, gold reserved for the brand, stars and primary actions,
/// cinnabar for hearts and warnings. Flat surfaces separated by hairlines; no gradients, glass or glow.
/// Contrast pairs are checked in replica/design/contrast.py (AA).
enum Theme {
    // Elevation order: canvas → surface1 → surface2 → border
    static let canvas = Color(hex: "0E1117")
    static let surface1 = Color(hex: "151922")
    static let surface2 = Color(hex: "1D222D")
    static let border = Color(hex: "2A303C")
    static let text = Color(hex: "EDE7DA")
    static let textMuted = Color(hex: "A9A396")
    static let accent = Color(hex: "E8B53F")
    static let onAccent = Color(hex: "0E1117")
    static let signal = Color(hex: "F0705A")

    // Poster stand-in dyes (traditional pigments), all AA with `text`.
    static let dyes: [Color] = ["1F3354", "7A2E27", "2F5A4E", "6F4A14", "232733", "7C3B1C"].map { Color(hex: $0) }

    // Names kept so older call sites resolve to the new tokens.
    static let plumDeep = canvas
    static let plum = surface1
    static let card = surface1
    static let elevated = surface2
    static let rose = accent
    static let roseSoft = accent
    static let gold = accent
    static let lavender = textMuted
    static let textDim = textMuted
    static let stroke = border
    static let background = canvas
    static let roseGradient = accent
    static let plusGradient = accent

    // MARK: Type — Newsreader (SIL OFL 1.1) for headings and reading, system sans for interface text.
    static func display(_ size: CGFloat, relativeTo style: Font.TextStyle = .title) -> Font {
        .custom("NewsreaderDisplay-SemiBold", size: size, relativeTo: style)
    }
    static func displayMedium(_ size: CGFloat, relativeTo style: Font.TextStyle = .title) -> Font {
        .custom("NewsreaderDisplay-Medium", size: size, relativeTo: style)
    }
    static func displayItalic(_ size: CGFloat, relativeTo style: Font.TextStyle = .title2) -> Font {
        .custom("NewsreaderDisplay-Italic", size: size, relativeTo: style)
    }
    static func reading(_ size: CGFloat = 17) -> Font { .custom("NewsreaderText-Regular", size: size, relativeTo: .body) }
    static func readingItalic(_ size: CGFloat = 17) -> Font { .custom("NewsreaderText-Italic", size: size, relativeTo: .body) }
    static func title(_ size: CGFloat = 28) -> Font { display(size) }

    /// Animations are frozen while UI tests capture screenshots (XCUITest waits for the app to idle).
    static let isUITest = ProcessInfo.processInfo.arguments.contains("-ui-scenario")

    /// Opaque, hairline-ruled bars (the app opts out of the translucent system material).
    @MainActor static func configureAppearance() {
        let tab = UITabBarAppearance()
        tab.configureWithOpaqueBackground()
        tab.backgroundColor = UIColor(canvas)
        tab.shadowColor = UIColor(border)
        let normal = UIColor(textMuted), selected = UIColor(accent)
        let label = UIFont.systemFont(ofSize: 10, weight: .semibold)
        for item in [tab.stackedLayoutAppearance, tab.inlineLayoutAppearance, tab.compactInlineLayoutAppearance] {
            item.normal.iconColor = normal; item.selected.iconColor = selected
            item.normal.titleTextAttributes = [.foregroundColor: normal, .font: label]
            item.selected.titleTextAttributes = [.foregroundColor: selected, .font: label]
        }
        UITabBar.appearance().standardAppearance = tab
        UITabBar.appearance().scrollEdgeAppearance = tab

        let nav = UINavigationBarAppearance()
        nav.configureWithOpaqueBackground()
        nav.backgroundColor = UIColor(canvas)
        nav.shadowColor = UIColor(border)
        let serif = UIFont(name: "NewsreaderDisplay-SemiBold", size: 18) ?? UIFont.systemFont(ofSize: 17, weight: .semibold)
        nav.titleTextAttributes = [.foregroundColor: UIColor(text), .font: serif]
        nav.largeTitleTextAttributes = [.foregroundColor: UIColor(text), .font: UIFont(name: "NewsreaderDisplay-SemiBold", size: 32) ?? serif]
        UINavigationBar.appearance().standardAppearance = nav
        UINavigationBar.appearance().scrollEdgeAppearance = nav
        UINavigationBar.appearance().compactAppearance = nav
        UINavigationBar.appearance().tintColor = UIColor(accent)
    }
}

extension Color {
    init(hex: String) {
        var v: UInt64 = 0
        Scanner(string: hex.trimmingCharacters(in: CharacterSet(charactersIn: "#"))).scanHexInt64(&v)
        self.init(.sRGB, red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255, blue: Double(v & 0xFF) / 255, opacity: 1)
    }
}

extension NameColor { var color: Color { Color(hex: hex) } }

struct CardBackground: ViewModifier {
    var radius: CGFloat = 8
    func body(content: Content) -> some View {
        content
            .background(Theme.surface1, in: RoundedRectangle(cornerRadius: min(radius, 8), style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: min(radius, 8), style: .continuous).strokeBorder(Theme.border, lineWidth: 1))
    }
}

/// 1pt rule used instead of nesting cards.
struct Rule: View {
    var body: some View { Rectangle().fill(Theme.border).frame(height: 1).accessibilityHidden(true) }
}

extension View {
    func card(_ radius: CGFloat = 8) -> some View { modifier(CardBackground(radius: radius)) }

    func screenBackground() -> some View {
        background(Theme.canvas.ignoresSafeArea())
            .scrollContentBackground(.hidden)
            .toolbarBackground(Theme.canvas, for: .navigationBar)
            .toolbarBackgroundVisibility(.visible, for: .navigationBar)
    }

    /// Small tracked uppercase label above a heading or value.
    func eyebrow() -> some View {
        font(.system(size: 11, weight: .semibold)).tracking(1.3).textCase(.uppercase).foregroundStyle(Theme.textMuted)
    }
}

/// The KDramaVerse wordmark (vector PDF, gold gradient script). Works on dark and light grounds.
struct Wordmark: View {
    var height: CGFloat = 34
    var body: some View {
        Image("Wordmark").resizable().scaledToFit().frame(height: height)
            .accessibilityLabel("KDramaVerse").accessibilityAddTraits(.isHeader)
    }
}

struct PrimaryButtonStyle: ButtonStyle {
    var fill: AnyShapeStyle = AnyShapeStyle(Theme.accent)
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(Theme.onAccent)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(fill, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            .opacity(configuration.isPressed ? 0.85 : 1)
    }
}

struct ChipStyle: ButtonStyle {
    var selected: Bool
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14, weight: .medium))
            .padding(.horizontal, 12).padding(.vertical, 7)
            .foregroundStyle(selected ? Theme.onAccent : Theme.text)
            .background(selected ? Theme.accent : Color.clear, in: RoundedRectangle(cornerRadius: 4, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 4, style: .continuous).strokeBorder(selected ? Theme.accent : Theme.border, lineWidth: 1))
    }
}
