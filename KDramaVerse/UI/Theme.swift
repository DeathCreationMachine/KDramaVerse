import SwiftUI
import UIKit

/// KDramaVerse design tokens — styled as a printed Seoul drama journal:
/// warm paper, ink charcoal, one persimmon-red accent, sage & ochre secondaries,
/// hairline rules, serif display type, 4/8pt spacing grid.
/// All color tokens resolve dynamically for Light (paper) and Dark (ink) modes.
enum Theme {
    // MARK: Dynamic Light / Dark tokens
    private static func dynamic(light: Int, dark: Int) -> Color {
        Color(UIColor { traits in
            UIColor(hexInt: traits.userInterfaceStyle == .dark ? dark : light)
        })
    }

    static func hex(_ value: Int) -> Color {
        Color(
            red: Double((value >> 16) & 0xFF) / 255.0,
            green: Double((value >> 8) & 0xFF) / 255.0,
            blue: Double(value & 0xFF) / 255.0
        )
    }

    static let canvas = dynamic(light: 0xF7F2EA, dark: 0x16130F)     // warm paper / ink
    static let surface1 = dynamic(light: 0xFFFBF4, dark: 0x201B15)   // card / surface
    static let surface2 = dynamic(light: 0xEFE7DA, dark: 0x2A231B)   // subtle inset
    static let border = dynamic(light: 0xE0D4BE, dark: 0x3A3226)     // hairline rule
    static let text = dynamic(light: 0x1C1A17, dark: 0xF0E7D8)       // ink
    static let textMuted = dynamic(light: 0x55493A, dark: 0xC9BBA3)  // soft ink
    static let accent = dynamic(light: 0xB23A24, dark: 0xE0684F)     // persimmon
    static let onAccent = dynamic(light: 0xFFFBF4, dark: 0x16130F)   // seal ink
    static let signal = dynamic(light: 0xB23A24, dark: 0xE0684F)     // persimmon
    static let sage = dynamic(light: 0x5F7052, dark: 0xA9BC9B)       // sage
    static let ochre = dynamic(light: 0x8A651F, dark: 0xD9B36A)      // ochre (stars & badges)

    // Scheme-aware helpers matching journal vocabulary
    static let paper = canvas
    static let surface = surface1
    static let ink = text
    static let inkSoft = textMuted
    static let persimmon = accent
    static let hairline = border
    static let sealInk = onAccent

    // Legacy aliases preserved so all existing call sites resolve cleanly
    static let plumDeep = canvas
    static let plum = surface1
    static let card = surface1
    static let elevated = surface2
    static let rose = accent
    static let roseSoft = accent
    static let gold = ochre
    static let lavender = textMuted
    static let textDim = textMuted
    static let stroke = border
    static let background = canvas
    static let roseGradient = accent
    static let plusGradient = accent

    // Poster stand-in palettes (flat muted paper & pigment fields)
    struct PosterPalette: Sendable {
        let field: Int
        let type: Int
        let motif: Int
    }

    static let posterPalettes: [PosterPalette] = [
        PosterPalette(field: 0xEFE3D0, type: 0x2B2118, motif: 0xB23A24),
        PosterPalette(field: 0x2E3A33, type: 0xEFE3D0, motif: 0xD9B36A),
        PosterPalette(field: 0xD9C7A7, type: 0x3A2A1A, motif: 0x5F7052),
        PosterPalette(field: 0x41362B, type: 0xF0E7D8, motif: 0xE0684F),
        PosterPalette(field: 0xC9D2C0, type: 0x26301F, motif: 0xB23A24),
        PosterPalette(field: 0xE3D5C3, type: 0x402A20, motif: 0x8A651F),
        PosterPalette(field: 0x33302E, type: 0xEFE3D0, motif: 0xA9BC9B),
        PosterPalette(field: 0xE8DCC8, type: 0x2B2118, motif: 0x2E4A6B),
        PosterPalette(field: 0x5C3A2E, type: 0xF3E9D7, motif: 0xD9B36A),
        PosterPalette(field: 0xD8CDB8, type: 0x33302E, motif: 0xB23A24),
    ]

    static let dyes: [Color] = posterPalettes.map { hex($0.field) }

    // MARK: 4/8pt Spacing & Radius
    enum Space {
        static let xs: CGFloat = 4
        static let s: CGFloat = 8
        static let m: CGFloat = 16
        static let l: CGFloat = 24
        static let xl: CGFloat = 32
    }

    enum Radius {
        static let small: CGFloat = 4   // posters, chips
        static let medium: CGFloat = 8  // fields, banners, cards
    }

    // MARK: Type — Serif (New York) for display & editorial copy, sans for UI, monospaced digits for stats.
    static func display(_ size: CGFloat, relativeTo style: Font.TextStyle = .title) -> Font {
        .system(size: size, weight: .bold, design: .serif)
    }
    static func headline(_ size: CGFloat = 20) -> Font {
        .system(size: size, weight: .semibold, design: .serif)
    }
    static func displayMedium(_ size: CGFloat, relativeTo style: Font.TextStyle = .title) -> Font {
        .system(size: size, weight: .semibold, design: .serif)
    }
    static func displayItalic(_ size: CGFloat, relativeTo style: Font.TextStyle = .title2) -> Font {
        .system(size: size, weight: .semibold, design: .serif).italic()
    }
    static func reading(_ size: CGFloat = 16) -> Font {
        .system(size: size, weight: .regular, design: .serif)
    }
    static func readingItalic(_ size: CGFloat = 16) -> Font {
        .system(size: size, weight: .regular, design: .serif).italic()
    }
    static func title(_ size: CGFloat = 28) -> Font { display(size) }

    static let body = Font.system(size: 15)
    static let small = Font.system(size: 13)
    static let caption = Font.system(size: 12)
    static let microLabel = Font.system(size: 11, weight: .semibold)
    static func tabular(_ size: CGFloat = 15, weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .monospaced)
    }

    /// Animations are frozen while UI tests capture screenshots (XCUITest waits for the app to idle).
    static let isUITest = ProcessInfo.processInfo.arguments.contains("-ui-scenario")

    /// Opaque, hairline-ruled bars adapting dynamically to Light (paper) and Dark (ink).
    @MainActor static func configureAppearance() {
        let paperUI = UIColor { $0.userInterfaceStyle == .dark ? UIColor(hexInt: 0x16130F) : UIColor(hexInt: 0xF7F2EA) }
        let borderUI = UIColor { $0.userInterfaceStyle == .dark ? UIColor(hexInt: 0x3A3226) : UIColor(hexInt: 0xE0D4BE) }
        let inkUI = UIColor { $0.userInterfaceStyle == .dark ? UIColor(hexInt: 0xF0E7D8) : UIColor(hexInt: 0x1C1A17) }
        let inkSoftUI = UIColor { $0.userInterfaceStyle == .dark ? UIColor(hexInt: 0xC9BBA3) : UIColor(hexInt: 0x55493A) }
        let persimmonUI = UIColor { $0.userInterfaceStyle == .dark ? UIColor(hexInt: 0xE0684F) : UIColor(hexInt: 0xB23A24) }

        let tab = UITabBarAppearance()
        tab.configureWithOpaqueBackground()
        tab.backgroundColor = paperUI
        tab.shadowColor = borderUI
        let label = UIFont.systemFont(ofSize: 10, weight: .semibold)
        for item in [tab.stackedLayoutAppearance, tab.inlineLayoutAppearance, tab.compactInlineLayoutAppearance] {
            item.normal.iconColor = inkSoftUI
            item.selected.iconColor = persimmonUI
            item.normal.titleTextAttributes = [.foregroundColor: inkSoftUI, .font: label]
            item.selected.titleTextAttributes = [.foregroundColor: persimmonUI, .font: label]
        }
        UITabBar.appearance().standardAppearance = tab
        UITabBar.appearance().scrollEdgeAppearance = tab

        let nav = UINavigationBarAppearance()
        nav.configureWithOpaqueBackground()
        nav.backgroundColor = paperUI
        nav.shadowColor = borderUI
        let serifBase = UIFont.systemFont(ofSize: 18, weight: .semibold)
        let serifTitle = serifBase.fontDescriptor.withDesign(.serif).map { UIFont(descriptor: $0, size: 18) } ?? serifBase
        let serifLargeBase = UIFont.systemFont(ofSize: 32, weight: .bold)
        let serifLarge = serifLargeBase.fontDescriptor.withDesign(.serif).map { UIFont(descriptor: $0, size: 32) } ?? serifLargeBase
        nav.titleTextAttributes = [.foregroundColor: inkUI, .font: serifTitle]
        nav.largeTitleTextAttributes = [.foregroundColor: inkUI, .font: serifLarge]
        UINavigationBar.appearance().standardAppearance = nav
        UINavigationBar.appearance().scrollEdgeAppearance = nav
        UINavigationBar.appearance().compactAppearance = nav
        UINavigationBar.appearance().tintColor = persimmonUI
    }
}

extension UIColor {
    convenience init(hexInt value: Int) {
        self.init(
            red: CGFloat((value >> 16) & 0xFF) / 255.0,
            green: CGFloat((value >> 8) & 0xFF) / 255.0,
            blue: CGFloat(value & 0xFF) / 255.0,
            alpha: 1.0
        )
    }
}

extension Color {
    init(hex: String) {
        var v: UInt64 = 0
        Scanner(string: hex.trimmingCharacters(in: CharacterSet(charactersIn: "#"))).scanHexInt64(&v)
        self.init(.sRGB, red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255, blue: Double(v & 0xFF) / 255, opacity: 1)
    }
}

/// Contrast-audited Light & Dark username dye palette matching the printed Seoul journal theme.
extension NameColor {
    var color: Color {
        switch self {
        case .standard: Theme.ink
        case .rose: Theme.persimmon
        case .gold: Color(UIColor { $0.userInterfaceStyle == .dark ? UIColor(hexInt: 0xD9B36A) : UIColor(hexInt: 0x7A5A1A) })
        case .mint: Color(UIColor { $0.userInterfaceStyle == .dark ? UIColor(hexInt: 0xA9BC9B) : UIColor(hexInt: 0x4E6143) })
        case .sky: Color(UIColor { $0.userInterfaceStyle == .dark ? UIColor(hexInt: 0x9DBBD9) : UIColor(hexInt: 0x2E4A6B) })
        case .lavender: Color(UIColor { $0.userInterfaceStyle == .dark ? UIColor(hexInt: 0xD99AA6) : UIColor(hexInt: 0x6E2F3C) })
        case .coral: Color(UIColor { $0.userInterfaceStyle == .dark ? UIColor(hexInt: 0x8FC4B4) : UIColor(hexInt: 0x24544A) })
        case .aurora: Color(UIColor { $0.userInterfaceStyle == .dark ? UIColor(hexInt: 0xD9A86A) : UIColor(hexInt: 0x7C4A21) })
        }
    }

    var journalLabel: String {
        switch self {
        case .standard: "Ink"
        case .rose: "Persimmon"
        case .gold: "Ochre"
        case .mint: "Sage"
        case .sky: "Indigo dye"
        case .lavender: "Plum wine"
        case .coral: "Pine"
        case .aurora: "Bronze"
        }
    }
}

struct CardBackground: ViewModifier {
    var radius: CGFloat = Theme.Radius.medium
    func body(content: Content) -> some View {
        content
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: min(radius, Theme.Radius.medium), style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: min(radius, Theme.Radius.medium), style: .continuous).strokeBorder(Theme.hairline, lineWidth: 1))
    }
}

/// 1pt hairline rule used instead of heavy shadows or nested cards.
struct Rule: View {
    var body: some View { Rectangle().fill(Theme.hairline).frame(height: 1).accessibilityHidden(true) }
}

typealias Hairline = Rule

extension View {
    func card(_ radius: CGFloat = Theme.Radius.medium) -> some View { modifier(CardBackground(radius: radius)) }

    func screenBackground() -> some View {
        background(Theme.paper.ignoresSafeArea())
            .scrollContentBackground(.hidden)
            .toolbarBackground(Theme.paper, for: .navigationBar)
            .toolbarBackgroundVisibility(.visible, for: .navigationBar)
    }

    /// Small tracked uppercase label above a heading or value.
    func eyebrow() -> some View {
        font(Theme.microLabel).tracking(1.6).textCase(.uppercase).foregroundStyle(Theme.inkSoft)
    }
}

// MARK: - Wordmark
//
// "KDrama" set in bold ink serif, "Verse" in persimmon serif italic,
// tight tracking, preceded by a small persimmon seal stamp (dojang style)
// carrying the character 한. No emoji, no gradient.

struct Wordmark: View {
    var height: CGFloat = 26
    var body: some View {
        let size = max(16, min(height * 0.78, 34))
        HStack(spacing: Theme.Space.s) {
            ZStack {
                RoundedRectangle(cornerRadius: 3)
                    .fill(Theme.persimmon)
                Text("한")
                    .font(.system(size: size * 0.58, weight: .bold, design: .serif))
                    .foregroundStyle(Theme.sealInk)
            }
            .frame(width: size * 0.92, height: size * 0.92)
            .accessibilityHidden(true)

            (Text("KDrama").font(.system(size: size, weight: .bold, design: .serif))
                .foregroundColor(Theme.ink)
             + Text("Verse").font(.system(size: size, weight: .bold, design: .serif).italic())
                .foregroundColor(Theme.persimmon))
                .tracking(-0.5)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("KDramaVerse")
        .accessibilityAddTraits(.isHeader)
    }
}

struct PrimaryButtonStyle: ButtonStyle {
    var fill: AnyShapeStyle = AnyShapeStyle(Theme.persimmon)
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(Theme.sealInk)
            .frame(maxWidth: .infinity, minHeight: 48)
            .background(fill, in: RoundedRectangle(cornerRadius: Theme.Radius.medium, style: .continuous))
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}

struct SecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(Theme.ink)
            .frame(maxWidth: .infinity, minHeight: 48)
            .background(Theme.surface.opacity(configuration.isPressed ? 0.7 : 1),
                        in: RoundedRectangle(cornerRadius: Theme.Radius.medium, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Theme.Radius.medium, style: .continuous)
                .strokeBorder(Theme.hairline, lineWidth: 1))
    }
}

struct ChipStyle: ButtonStyle {
    var selected: Bool
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.small)
            .padding(.horizontal, 12).padding(.vertical, 7)
            .foregroundStyle(selected ? Theme.sealInk : Theme.ink)
            .background(selected ? Theme.persimmon : Theme.surface, in: Capsule())
            .overlay(Capsule().strokeBorder(selected ? Color.clear : Theme.hairline, lineWidth: 1))
            .frame(minHeight: 36)
    }
}
