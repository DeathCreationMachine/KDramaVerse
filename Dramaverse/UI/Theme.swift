import SwiftUI

enum Theme {
    static let plumDeep = Color(hex: "12061A")
    static let plum = Color(hex: "1E0B29")
    static let card = Color(hex: "2A1238")
    static let elevated = Color(hex: "3A1A4A")
    static let rose = Color(hex: "FF5C8A")
    static let roseSoft = Color(hex: "FF8FB1")
    static let gold = Color(hex: "F2C17D")
    static let lavender = Color(hex: "C9A7FF")
    static let text = Color(hex: "F5EEF8")
    static let textDim = Color(hex: "B9A6C4")
    static let stroke = Color.white.opacity(0.08)

    static let background = LinearGradient(colors: [Color(hex: "241033"), plumDeep, Color(hex: "0C0412")],
                                            startPoint: .top, endPoint: .bottom)
    static let roseGradient = LinearGradient(colors: [Color(hex: "FF7FA3"), Color(hex: "FF5C8A")], startPoint: .topLeading, endPoint: .bottomTrailing)
    static let plusGradient = LinearGradient(colors: [Color(hex: "F2C17D"), Color(hex: "FF8FB1"), Color(hex: "C9A7FF")],
                                             startPoint: .topLeading, endPoint: .bottomTrailing)

    static func title(_ size: CGFloat = 28) -> Font { .system(size: size, weight: .bold, design: .serif) }

    /// Animations are frozen while UI tests capture screenshots (XCUITest waits for the app to idle).
    static let isUITest = ProcessInfo.processInfo.arguments.contains("-ui-scenario")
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
    var radius: CGFloat = 18
    func body(content: Content) -> some View {
        content
            .background(Theme.card.opacity(0.85), in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(Theme.stroke))
    }
}

extension View {
    func card(_ radius: CGFloat = 18) -> some View { modifier(CardBackground(radius: radius)) }

    func screenBackground() -> some View {
        background(Theme.background.ignoresSafeArea())
            .scrollContentBackground(.hidden)
            .toolbarBackground(Theme.plumDeep.opacity(0.9), for: .navigationBar)
    }
}

struct PrimaryButtonStyle: ButtonStyle {
    var fill: AnyShapeStyle = AnyShapeStyle(Theme.roseGradient)
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(Theme.plumDeep)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(fill, in: Capsule())
            .opacity(configuration.isPressed ? 0.8 : 1)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
    }
}

struct ChipStyle: ButtonStyle {
    var selected: Bool
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .padding(.horizontal, 14).padding(.vertical, 8)
            .foregroundStyle(selected ? Theme.plumDeep : Theme.text)
            .background(selected ? AnyShapeStyle(Theme.roseGradient) : AnyShapeStyle(Theme.card), in: Capsule())
            .overlay(Capsule().strokeBorder(Theme.stroke))
    }
}
