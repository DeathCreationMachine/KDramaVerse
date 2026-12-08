import SwiftUI

// MARK: - Poster

struct PosterView: View {
    let showId: Int
    let title: String
    var subtitle: String? = nil
    let posterPath: String?
    var width: CGFloat? = nil

    var body: some View {
        ZStack {
            if let url = TMDBImage.url(posterPath, size: "w342") {
                AsyncImage(url: url, transaction: Transaction(animation: .easeOut(duration: 0.2))) { phase in
                    if let image = phase.image { image.resizable().scaledToFill() } else { GeneratedPoster(showId: showId, title: title, subtitle: subtitle) }
                }
            } else {
                GeneratedPoster(showId: showId, title: title, subtitle: subtitle)
            }
        }
        .modifier(PosterSizing(width: width))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.stroke))
        .accessibilityLabel(title)
    }
}

private struct PosterSizing: ViewModifier {
    let width: CGFloat?
    func body(content: Content) -> some View {
        if let width { content.frame(width: width, height: width * 1.5) } else { content.aspectRatio(2 / 3, contentMode: .fit) }
    }
}

/// Original typographic poster used when there's no TMDB artwork (demo catalog / missing poster).
struct GeneratedPoster: View {
    let showId: Int
    let title: String
    var subtitle: String?

    private static let palettes: [[String]] = [
        ["FF5C8A", "5B1A6E", "1E0B29"], ["F2C17D", "B8406E", "2A0F33"], ["C9A7FF", "6B3FA0", "1A0B2E"],
        ["7EE3C4", "2E6F7A", "14122B"], ["FF8A6B", "8E2D5A", "1E0B29"], ["7CC8FF", "4A3C9E", "160A26"],
    ]

    var body: some View {
        let p = Self.palettes[abs(showId) % Self.palettes.count].map { Color(hex: $0) }
        GeometryReader { geo in
            ZStack(alignment: .bottomLeading) {
                LinearGradient(colors: [p[0], p[1], p[2]], startPoint: .topTrailing, endPoint: .bottomLeading)
                Circle().fill(p[0].opacity(0.55)).frame(width: geo.size.width * 0.9).blur(radius: 18)
                    .offset(x: geo.size.width * 0.35, y: -geo.size.height * 0.28)
                Image(systemName: ["moon.stars.fill", "sparkles", "heart.fill", "leaf.fill", "umbrella.fill", "crown.fill"][abs(showId) % 6])
                    .font(.system(size: geo.size.width * 0.32)).foregroundStyle(.white.opacity(0.22))
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing).padding(geo.size.width * 0.1)
                VStack(alignment: .leading, spacing: 2) {
                    if let subtitle { Text(subtitle).font(.system(size: max(geo.size.width * 0.075, 8))).foregroundStyle(.white.opacity(0.75)) }
                    Text(title).font(.system(size: max(geo.size.width * 0.12, 10), weight: .bold, design: .serif))
                        .foregroundStyle(.white).lineLimit(3).minimumScaleFactor(0.6)
                }
                .padding(geo.size.width * 0.08)
            }
        }
    }
}

// MARK: - Avatars & names

struct AuraRing: View {
    let aura: AvatarAura
    let size: CGFloat
    @State private var spin = false

    private var colors: [Color] {
        switch aura {
        case .none: [.clear]
        case .petals: [Theme.rose, Theme.roseSoft, .white, Theme.rose]
        case .moonlight: [Theme.lavender, .white, Color(hex: "7CC8FF"), Theme.lavender]
        case .neonHeart: [Color(hex: "FF2E6E"), Color(hex: "FF7AD9"), Color(hex: "FF2E6E")]
        case .starfall: [Theme.gold, .white, Theme.gold, Color(hex: "FF8A6B"), Theme.gold]
        }
    }

    var body: some View {
        if aura != .none {
            ZStack {
                Circle().strokeBorder(AngularGradient(colors: colors, center: .center), lineWidth: size * 0.06)
                    .rotationEffect(.degrees(spin ? 360 : 0))
                Circle().stroke(colors[0].opacity(0.5), lineWidth: size * 0.02).blur(radius: size * 0.05)
                    .scaleEffect(spin ? 1.06 : 0.98)
            }
            .frame(width: size * 1.16, height: size * 1.16)
            .onAppear {
                guard !Theme.isUITest else { return }
                withAnimation(.linear(duration: 4).repeatForever(autoreverses: false)) { spin = true }
            }
            .accessibilityHidden(true)
        }
    }
}

struct AvatarView: View {
    let profile: PublicProfile?
    var size: CGFloat = 44

    var body: some View {
        ZStack {
            let url = profile?.avatarURL.flatMap(URL.init(string:))
            RemoteImage(url: url) { initials }
                .frame(width: size, height: size)
                .clipShape(Circle())
            AuraRing(aura: profile?.aura ?? .none, size: size)
        }
        .frame(width: size * 1.16, height: size * 1.16)
    }

    private var initials: some View {
        ZStack {
            Circle().fill(LinearGradient(colors: [Theme.elevated, Theme.card], startPoint: .top, endPoint: .bottom))
            Text(String((profile?.username ?? "?").prefix(1)).uppercased())
                .font(.system(size: size * 0.42, weight: .bold, design: .serif))
                .foregroundStyle(profile?.nameColor.color ?? Theme.text)
        }
    }
}

struct UserNameLabel: View {
    let profile: PublicProfile?
    var font: Font = .subheadline.weight(.semibold)

    var body: some View {
        HStack(spacing: 4) {
            Text(profile?.username ?? "former member")
                .font(font)
                .foregroundStyle(profile.map { $0.isPlus ? $0.nameColor.color : Theme.text } ?? Theme.textDim)
            if profile?.isPlus == true {
                Image(systemName: "crown.fill").font(.caption2).foregroundStyle(Theme.gold).accessibilityLabel("Plus member")
            }
        }
    }
}

struct BadgeChip: View {
    let badge: BadgeInfo
    var compact = false
    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: badge.symbol).font(.caption.weight(.bold))
                .foregroundStyle(badge.plusOnly ? AnyShapeStyle(Theme.plusGradient) : AnyShapeStyle(Theme.roseSoft))
            if !compact { Text(badge.title).font(.caption.weight(.semibold)).foregroundStyle(Theme.text) }
        }
        .padding(.horizontal, compact ? 7 : 10).padding(.vertical, 6)
        .background(Theme.elevated.opacity(0.8), in: Capsule())
        .overlay(Capsule().strokeBorder(badge.plusOnly ? AnyShapeStyle(Theme.plusGradient) : AnyShapeStyle(Theme.stroke)))
    }
}

struct PlusTag: View {
    var body: some View {
        Text("PLUS").font(.caption2.weight(.heavy)).kerning(1)
            .padding(.horizontal, 6).padding(.vertical, 2)
            .foregroundStyle(Theme.plumDeep)
            .background(Theme.plusGradient, in: Capsule())
    }
}

// MARK: - Misc

struct SectionHeader: View {
    let title: String
    var action: String? = nil
    var onAction: (() -> Void)? = nil
    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).font(Theme.title(21)).foregroundStyle(Theme.text)
            Spacer()
            if let action, let onAction {
                Button(action, action: onAction).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.roseSoft)
            }
        }
    }
}

struct RatingBadge: View {
    let value: Double
    var label: String? = nil
    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: "star.fill").foregroundStyle(Theme.gold)
            Text(String(format: "%.1f", value)).foregroundStyle(Theme.text)
            if let label { Text(label).foregroundStyle(Theme.textDim) }
        }
        .font(.caption.weight(.bold))
    }
}

struct EmptyState: View {
    let symbol: String
    let title: String
    let message: String
    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: symbol).font(.system(size: 40)).foregroundStyle(Theme.roseSoft)
            Text(title).font(Theme.title(20)).foregroundStyle(Theme.text)
            Text(message).font(.subheadline).foregroundStyle(Theme.textDim).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(28)
    }
}

/// Shown when TMDB isn't configured: makes it obvious the catalog is sample data.
struct DemoCatalogNotice: View {
    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "key.horizontal.fill").foregroundStyle(Theme.gold)
            VStack(alignment: .leading, spacing: 2) {
                Text("Demo catalog").font(.subheadline.weight(.bold)).foregroundStyle(Theme.text)
                Text("The TMDB API key isn't set yet, so you're seeing sample K-dramas. Add TMDB_API_KEY to load the real database.")
                    .font(.caption).foregroundStyle(Theme.textDim)
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .card(14)
        .accessibilityIdentifier("tmdbPlaceholder")
    }
}

/// TMDB attribution required by the TMDB API terms.
struct TMDBAttribution: View {
    var body: some View {
        VStack(spacing: 4) {
            Text("Data provided by TMDB").font(.caption.weight(.bold)).foregroundStyle(Theme.textDim)
            Text("This product uses the TMDB API but is not endorsed or certified by TMDB.")
                .font(.caption2).foregroundStyle(Theme.textDim.opacity(0.8)).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
    }
}

struct ErrorBanner: View {
    let message: String
    var body: some View {
        Label(message, systemImage: "exclamationmark.triangle.fill")
            .font(.footnote).foregroundStyle(Theme.text)
            .padding(10).frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.rose.opacity(0.18), in: RoundedRectangle(cornerRadius: 12))
    }
}

extension Date {
    var relative: String {
        let f = RelativeDateTimeFormatter()
        f.unitsStyle = .short
        return f.localizedString(for: self, relativeTo: Date())
    }
}
