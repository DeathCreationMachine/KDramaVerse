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
            if let url = ShowImage.url(posterPath) {
                AsyncImage(url: url, transaction: Transaction(animation: .easeOut(duration: 0.2))) { phase in
                    if let image = phase.image { image.resizable().scaledToFill() } else { GeneratedPoster(showId: showId, title: title, subtitle: subtitle) }
                }
            } else {
                GeneratedPoster(showId: showId, title: title, subtitle: subtitle)
            }
        }
        .modifier(PosterSizing(width: width))
        .clipShape(RoundedRectangle(cornerRadius: 3, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 3, style: .continuous).strokeBorder(Color.white.opacity(0.1), lineWidth: 1))
        .accessibilityLabel(title)
    }
}

private struct PosterSizing: ViewModifier {
    let width: CGFloat?
    func body(content: Content) -> some View {
        if let width { content.frame(width: width, height: width * 1.5) } else { content.aspectRatio(2 / 3, contentMode: .fit) }
    }
}

/// Original typographic poster used when there's no poster artwork (demo catalog / missing poster).
/// Flat pigment field, one geometric mark, Korean title set large. No gradients or symbols.
struct GeneratedPoster: View {
    let showId: Int
    let title: String
    var subtitle: String?

    var body: some View {
        let idx = abs(showId)
        let field = Theme.dyes[idx % Theme.dyes.count]
        GeometryReader { geo in
            let w = geo.size.width
            ZStack(alignment: .bottomLeading) {
                field
                mark(index: idx / 6, width: w, height: geo.size.height)
                VStack(alignment: .leading, spacing: w * 0.03) {
                    Rectangle().fill(Theme.text.opacity(0.7)).frame(width: w * 0.16, height: 1)
                    Text(subtitle ?? title)
                        .font(Theme.display(max(w * 0.15, 11), relativeTo: .headline)).foregroundStyle(Theme.text)
                        .lineLimit(3).minimumScaleFactor(0.55)
                    if subtitle != nil {
                        Text(title).font(.system(size: max(w * 0.07, 8), weight: .medium)).tracking(0.6)
                            .foregroundStyle(Theme.text.opacity(0.85)).lineLimit(2).minimumScaleFactor(0.7)
                    }
                }
                .padding(w * 0.09)
            }
        }
    }

    @ViewBuilder private func mark(index: Int, width w: CGFloat, height h: CGFloat) -> some View {
        switch index % 3 {
        case 0: // full moon
            Circle().fill(Theme.text.opacity(0.14)).frame(width: w * 0.62)
                .position(x: w * 0.68, y: h * 0.28)
        case 1: // ring
            Circle().strokeBorder(Theme.text.opacity(0.32), lineWidth: 1.2).frame(width: w * 0.7)
                .position(x: w * 0.62, y: h * 0.3)
        default: // eave line
            VStack(spacing: w * 0.04) {
                Rectangle().fill(Theme.text.opacity(0.22)).frame(height: 1)
                Rectangle().fill(Theme.text.opacity(0.22)).frame(height: 1).padding(.leading, w * 0.2)
            }
            .frame(width: w).position(x: w / 2, y: h * 0.3)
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
        case .petals: [Theme.signal, .white, Theme.signal]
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
            Circle().fill(Theme.surface2)
            Text(String((profile?.username ?? "?").prefix(1)).uppercased())
                .font(Theme.display(size * 0.42, relativeTo: .headline))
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
                Image(systemName: "crown.fill").font(.caption2).foregroundStyle(Theme.accent).accessibilityLabel("Plus member")
            }
        }
    }
}

struct BadgeChip: View {
    let badge: BadgeInfo
    var compact = false
    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: badge.symbol).font(.caption.weight(.semibold))
                .foregroundStyle(badge.plusOnly ? Theme.accent : Theme.textMuted)
            if !compact { Text(badge.title).font(.system(size: 12, weight: .medium)).foregroundStyle(Theme.text) }
        }
        .padding(.horizontal, compact ? 7 : 10).padding(.vertical, 6)
        .overlay(RoundedRectangle(cornerRadius: 4, style: .continuous).strokeBorder(badge.plusOnly ? Theme.accent.opacity(0.7) : Theme.border, lineWidth: 1))
    }
}

struct PlusTag: View {
    var body: some View {
        Text("PLUS").font(.system(size: 10, weight: .bold)).tracking(1)
            .padding(.horizontal, 5).padding(.vertical, 2)
            .foregroundStyle(Theme.onAccent)
            .background(Theme.accent, in: RoundedRectangle(cornerRadius: 2, style: .continuous))
    }
}

// MARK: - Misc

struct SectionHeader: View {
    let title: String
    var action: String? = nil
    var onAction: (() -> Void)? = nil
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Rule()
            HStack(alignment: .firstTextBaseline) {
                Text(title).font(Theme.display(22, relativeTo: .title3)).foregroundStyle(Theme.text)
                Spacer()
                if let action, let onAction {
                    Button(action, action: onAction).font(.system(size: 13, weight: .medium)).foregroundStyle(Theme.accent)
                }
            }
        }
    }
}

struct RatingBadge: View {
    let value: Double
    var label: String? = nil
    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: "star.fill").foregroundStyle(Theme.accent)
            Text(String(format: "%.1f", value)).foregroundStyle(Theme.text).monospacedDigit()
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
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(Theme.display(20, relativeTo: .title3)).foregroundStyle(Theme.text)
            Text(message).font(.subheadline).foregroundStyle(Theme.textMuted).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 24).padding(.horizontal, 20)
    }
}

/// Shown in demo mode: makes it obvious the catalog is sample data.
struct DemoCatalogNotice: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text("Sample catalog").eyebrow()
            Text("Demo mode: these are fictional dramas. The real catalog loads from TVmaze when you launch the app normally.")
                .font(.footnote).foregroundStyle(Theme.textMuted).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 10)
        .overlay(alignment: .top) { Rule() }
        .overlay(alignment: .bottom) { Rule() }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("demoCatalogNotice")
    }
}

/// TVmaze attribution (CC BY-SA 4.0 requires credit and a link).
struct TVmazeAttribution: View {
    var body: some View {
        VStack(spacing: 4) {
            Link(destination: AppConfig.tvmazeURL) {
                Text("Data from TVmaze").font(.caption.weight(.bold)).foregroundStyle(Theme.textDim).underline()
            }
            Text("Show information and images from TVmaze.com, licensed CC BY-SA 4.0.")
                .font(.caption2).foregroundStyle(Theme.textMuted).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .accessibilityIdentifier("tvmazeAttribution")
    }
}

struct ErrorBanner: View {
    let message: String
    var body: some View {
        Text(message)
            .font(.footnote).foregroundStyle(Theme.text)
            .padding(.vertical, 8).padding(.leading, 12).frame(maxWidth: .infinity, alignment: .leading)
            .overlay(alignment: .leading) { Rectangle().fill(Theme.signal).frame(width: 3) }
    }
}

extension Date {
    var relative: String {
        let f = RelativeDateTimeFormatter()
        f.unitsStyle = .short
        return f.localizedString(for: self, relativeTo: Date())
    }
}
