import SwiftUI

// MARK: - Poster

struct PosterView: View {
    let showId: Int
    let title: String
    var subtitle: String? = nil
    let posterPath: String?
    var width: CGFloat? = nil
    var showTitleOnFallback: Bool = true

    var body: some View {
        ZStack {
            if let url = ShowImage.url(posterPath) {
                AsyncImage(url: url, transaction: Transaction(animation: .easeOut(duration: 0.2))) { phase in
                    if let image = phase.image {
                        image.resizable().scaledToFill()
                    } else {
                        GeneratedPoster(showId: showId, title: title, subtitle: subtitle, showTitle: showTitleOnFallback)
                    }
                }
            } else {
                GeneratedPoster(showId: showId, title: title, subtitle: subtitle, showTitle: showTitleOnFallback)
            }
        }
        .modifier(PosterSizing(width: width))
        .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.small, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: Theme.Radius.small, style: .continuous)
                .strokeBorder(Color.black.opacity(0.12), lineWidth: 0.5)
        )
        .accessibilityLabel(title)
    }
}

private struct PosterSizing: ViewModifier {
    let width: CGFloat?
    func body(content: Content) -> some View {
        if let width { content.frame(width: width, height: width * 1.5) } else { content.aspectRatio(2.0 / 3.0, contentMode: .fit) }
    }
}

/// Typographic journal poster used while real TVmaze artwork loads or when a poster URL is missing.
/// Flat muted paper/pigment field, Korean title set large in serif, English title at foot, one geometric motif.
struct GeneratedPoster: View {
    let showId: Int
    let title: String
    var subtitle: String?
    var showTitle: Bool = true

    var body: some View {
        let idx = abs(showId)
        let palette = Theme.posterPalettes[idx % Theme.posterPalettes.count]
        GeometryReader { geo in
            let w = geo.size.width
            ZStack(alignment: .bottomLeading) {
                Theme.hex(palette.field)
                motifView(index: idx / Theme.posterPalettes.count, palette: palette, width: w)
                VStack(alignment: .leading, spacing: 2) {
                    Spacer()
                    Text(subtitle ?? title)
                        .font(.system(size: max(12, w * 0.17), weight: .bold, design: .serif))
                        .foregroundStyle(Theme.hex(palette.type))
                        .lineLimit(3)
                        .minimumScaleFactor(0.55)
                    if showTitle && subtitle != nil {
                        Text(title.uppercased())
                            .font(.system(size: max(7, w * 0.062), weight: .semibold))
                            .tracking(0.8)
                            .foregroundStyle(Theme.hex(palette.type).opacity(0.75))
                            .lineLimit(2)
                    }
                }
                .padding(max(6, w * 0.08))
            }
        }
    }

    @ViewBuilder
    private func motifView(index: Int, palette: Theme.PosterPalette, width w: CGFloat) -> some View {
        let color = Theme.hex(palette.motif)
        switch index % 4 {
        case 0: // sun disc
            Circle().fill(color.opacity(0.85))
                .frame(width: w * 0.42, height: w * 0.42)
                .offset(x: w * 0.42, y: -w * 0.55)
        case 1: // arch
            RoundedRectangle(cornerRadius: w * 0.3)
                .strokeBorder(color.opacity(0.8), lineWidth: max(1.5, w * 0.02))
                .frame(width: w * 0.62, height: w * 0.95)
                .offset(x: w * 0.3, y: -w * 0.42)
        case 2: // ruled lines
            VStack(alignment: .leading, spacing: w * 0.07) {
                ForEach(0..<4, id: \.self) { i in
                    Rectangle().fill(color.opacity(0.7))
                        .frame(width: w * (0.55 - Double(i) * 0.09), height: max(1.5, w * 0.018))
                }
            }
            .offset(x: -w * 0.32, y: -w * 0.62)
        default: // seal square
            ZStack {
                RoundedRectangle(cornerRadius: 3).fill(color)
                Text("한")
                    .font(.system(size: w * 0.16, weight: .bold, design: .serif))
                    .foregroundStyle(Theme.hex(palette.field))
            }
            .frame(width: w * 0.26, height: w * 0.26)
            .offset(x: w * 0.55, y: -w * 0.72)
        }
    }
}

// MARK: - Avatars & names

struct AuraRing: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let aura: AvatarAura
    let size: CGFloat
    @State private var spin = false

    private var strokeColor: Color {
        switch aura {
        case .none: .clear
        case .petals: Theme.persimmon
        case .moonlight: Theme.sage
        case .neonHeart: Theme.persimmon
        case .starfall: Theme.ochre
        }
    }

    var body: some View {
        if aura != .none {
            ZStack {
                if aura == .starfall {
                    Circle().strokeBorder(Theme.ochre, lineWidth: 1.5)
                    Circle().strokeBorder(Theme.ochre, lineWidth: 1).padding(3)
                } else {
                    Circle().strokeBorder(strokeColor, lineWidth: max(1.5, size * 0.05))
                        .rotationEffect(.degrees(spin && !reduceMotion ? 360 : 0))
                }
            }
            .frame(width: size * 1.12, height: size * 1.12)
            .onAppear {
                guard !Theme.isUITest && !reduceMotion else { return }
                withAnimation(.linear(duration: 6).repeatForever(autoreverses: false)) { spin = true }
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
                .overlay(Circle().strokeBorder(Theme.hairline, lineWidth: 1))
            AuraRing(aura: profile?.aura ?? .none, size: size)
        }
        .frame(width: size * 1.12, height: size * 1.12)
    }

    private var initials: some View {
        ZStack {
            Circle().fill(Theme.surface)
            Text(String((profile?.username ?? "?").prefix(1)).uppercased())
                .font(.system(size: size * 0.42, weight: .bold, design: .serif))
                .foregroundStyle(profile?.nameColor.color ?? Theme.ink)
        }
    }
}

struct UserNameLabel: View {
    let profile: PublicProfile?
    var font: Font = .system(size: 14, weight: .semibold)

    var body: some View {
        HStack(spacing: 5) {
            Text(profile.map { "@\($0.username)" } ?? "former member")
                .font(font)
                .foregroundStyle(profile.map { $0.isPlus ? $0.nameColor.color : Theme.ink } ?? Theme.inkSoft)
            if profile?.isPlus == true {
                Text("VERSE+")
                    .font(.system(size: 8, weight: .bold))
                    .tracking(0.8)
                    .foregroundStyle(Theme.sealInk)
                    .padding(.horizontal, 4).padding(.vertical, 2)
                    .background(Theme.persimmon, in: RoundedRectangle(cornerRadius: 2, style: .continuous))
                    .accessibilityLabel("Plus member")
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
                .foregroundStyle(badge.plusOnly ? Theme.ochre : Theme.sage)
            if !compact { Text(badge.title).font(.system(size: 12, weight: .medium)).foregroundStyle(Theme.ink) }
        }
        .padding(.horizontal, compact ? 7 : 10).padding(.vertical, 6)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.Radius.small, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Theme.Radius.small, style: .continuous)
            .strokeBorder(badge.plusOnly ? Theme.ochre.opacity(0.7) : Theme.hairline, lineWidth: 1))
    }
}

struct PlusTag: View {
    var body: some View {
        Text("VERSE+").font(.system(size: 9, weight: .bold)).tracking(0.8)
            .padding(.horizontal, 5).padding(.vertical, 2)
            .foregroundStyle(Theme.sealInk)
            .background(Theme.persimmon, in: RoundedRectangle(cornerRadius: 2, style: .continuous))
    }
}

// MARK: - Editorial Section Header & Shared Bits

struct SectionHeader: View {
    let title: String
    var action: String? = nil
    var onAction: (() -> Void)? = nil
    var body: some View {
        VStack(spacing: Theme.Space.s) {
            HStack(alignment: .firstTextBaseline) {
                Text(title.uppercased())
                    .font(Theme.microLabel)
                    .tracking(1.6)
                    .foregroundStyle(Theme.ink)
                Spacer()
                if let action, let onAction {
                    Button(action, action: onAction)
                        .font(Theme.caption)
                        .foregroundStyle(Theme.persimmon)
                        .frame(minHeight: 32)
                }
            }
            Hairline()
        }
    }
}

struct RatingBadge: View {
    let value: Double
    var label: String? = nil
    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "star.fill").foregroundStyle(Theme.ochre)
            Text(String(format: "%.1f", value)).font(Theme.tabular(12, weight: .semibold)).foregroundStyle(Theme.ink)
            if let label { Text(label).font(Theme.caption).foregroundStyle(Theme.inkSoft) }
        }
        .font(.caption.weight(.bold))
    }
}

struct EmptyState: View {
    let symbol: String
    let title: String
    let message: String
    var body: some View {
        VStack(spacing: Theme.Space.s) {
            Image(systemName: symbol)
                .font(.system(size: 30, weight: .light))
                .foregroundStyle(Theme.inkSoft)
            Text(title).font(Theme.headline(17)).foregroundStyle(Theme.ink)
            if !message.isEmpty {
                Text(message)
                    .font(Theme.small)
                    .foregroundStyle(Theme.inkSoft)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, Theme.Space.xl)
        .padding(.horizontal, Theme.Space.l)
    }
}

/// Shown in demo mode: makes it obvious the catalog is sample data.
struct DemoCatalogNotice: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text("Sample catalog").eyebrow()
            Text("Demo mode: these are fictional dramas. The real catalog loads from TVmaze when you launch the app normally.")
                .font(Theme.caption).foregroundStyle(Theme.inkSoft).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 10)
        .overlay(alignment: .top) { Hairline() }
        .overlay(alignment: .bottom) { Hairline() }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("demoCatalogNotice")
    }
}

/// TVmaze attribution (CC BY-SA 4.0 requires credit and a link).
struct TVmazeAttribution: View {
    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.xs) {
            Hairline()
            Text("KDramaVerse tracks metadata only. No video is hosted or streamed here — just your diary, your ratings and the conversation.")
                .font(Theme.caption).foregroundStyle(Theme.inkSoft)
            HStack(spacing: 6) {
                Link("Data from TVmaze", destination: AppConfig.tvmazeURL)
                    .font(.system(size: 11, weight: .semibold)).foregroundStyle(Theme.inkSoft).underline()
                Text("· CC BY-SA 4.0").font(.system(size: 11)).foregroundStyle(Theme.inkSoft)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, Theme.Space.s)
        .accessibilityIdentifier("tvmazeAttribution")
    }
}

struct ErrorBanner: View {
    let message: String
    var body: some View {
        Text(message)
            .font(Theme.small).foregroundStyle(Theme.ink)
            .padding(.vertical, 8).padding(.leading, 12).frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.surface)
            .overlay(alignment: .leading) { Rectangle().fill(Theme.persimmon).frame(width: 3) }
    }
}

extension Date {
    var relative: String {
        let f = RelativeDateTimeFormatter()
        f.unitsStyle = .short
        return f.localizedString(for: self, relativeTo: Date())
    }
}
