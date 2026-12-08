import SwiftUI
import UIKit

/// Shareable images for reviews, diary entries and lists, rendered with ImageRenderer (1080×1350, portrait).
struct ShareCardView: View {
    enum Content {
        case entry(LogEntry, author: PublicProfile?)
        case list(CustomList)
    }
    let content: Content
    var posters: [Int: UIImage] = [:]

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(hex: "3A1450"), Theme.plumDeep, Color(hex: "0C0412")], startPoint: .topLeading, endPoint: .bottomTrailing)
            Circle().fill(Theme.rose.opacity(0.35)).frame(width: 700).blur(radius: 120).offset(x: 320, y: -480)
            VStack(alignment: .leading, spacing: 36) {
                switch content {
                case .entry(let e, let author): entry(e, author)
                case .list(let l): list(l)
                }
                Spacer(minLength: 0)
                HStack(spacing: 14) {
                    Image(systemName: "moon.stars.fill").font(.system(size: 34)).foregroundStyle(Theme.roseSoft)
                    Text("KDramaVerse").font(.system(size: 38, weight: .bold, design: .serif)).foregroundStyle(Theme.text)
                    Spacer()
                    Text("Track · Rate · Share").font(.system(size: 26, weight: .semibold)).foregroundStyle(Theme.textDim)
                }
            }
            .padding(80)
        }
        .frame(width: 1080, height: 1350)
    }

    private func poster(_ id: Int, _ title: String, width: CGFloat) -> some View {
        Group {
            if let img = posters[id] { Image(uiImage: img).resizable().scaledToFill() } else { GeneratedPoster(showId: id, title: title, subtitle: nil) }
        }
        .frame(width: width, height: width * 1.5)
        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        .shadow(color: .black.opacity(0.5), radius: 30, y: 16)
    }

    @ViewBuilder private func entry(_ e: LogEntry, _ author: PublicProfile?) -> some View {
        HStack(alignment: .top, spacing: 48) {
            poster(e.showId, e.showName, width: 380)
            VStack(alignment: .leading, spacing: 20) {
                Text(e.showName).font(.system(size: 64, weight: .bold, design: .serif)).foregroundStyle(Theme.text).lineLimit(3).minimumScaleFactor(0.6)
                if let s = e.scopeLabel { Text(s).font(.system(size: 34, weight: .heavy)).foregroundStyle(Theme.roseSoft) }
                HStack(spacing: 14) {
                    Text(Stars.text(e.rating)).font(.system(size: 60)).foregroundStyle(Theme.gold)
                    if e.liked { Image(systemName: "heart.fill").font(.system(size: 48)).foregroundStyle(Theme.rose) }
                    if e.rewatch { Image(systemName: "arrow.triangle.2.circlepath").font(.system(size: 40)).foregroundStyle(Theme.lavender) }
                }
                Text("Watched \(e.watchedOn.formatted(.dateTime.month(.wide).day().year()))").font(.system(size: 28)).foregroundStyle(Theme.textDim)
                if let author { Text("by \(author.username)").font(.system(size: 30, weight: .semibold)).foregroundStyle(Theme.text) }
            }
        }
        if e.hasReview {
            Text(e.containsSpoilers ? "This review contains spoilers. Read it on KDramaVerse." : "“\(e.review)”")
                .font(.system(size: 40, weight: .regular, design: .serif)).foregroundStyle(Theme.text.opacity(0.95))
                .lineLimit(9).minimumScaleFactor(0.7)
        }
    }

    @ViewBuilder private func list(_ l: CustomList) -> some View {
        Text(l.ranked ? "RANKED LIST" : "LIST").font(.system(size: 28, weight: .heavy)).kerning(3).foregroundStyle(Theme.gold)
        Text("\(l.emoji.map { "\($0) " } ?? "")\(l.name)").font(.system(size: 72, weight: .bold, design: .serif)).foregroundStyle(Theme.text).lineLimit(3).minimumScaleFactor(0.6)
        if let o = l.owner { Text("by \(o.username) · \(l.entries.count) dramas").font(.system(size: 30, weight: .semibold)).foregroundStyle(Theme.textDim) }
        HStack(spacing: 20) {
            ForEach(Array(l.sortedEntries.prefix(4).enumerated()), id: \.offset) { i, e in
                VStack(alignment: .leading, spacing: 12) {
                    poster(e.snapshot.showId, e.snapshot.name, width: 210)
                    if l.ranked { Text("#\(i + 1)").font(.system(size: 34, weight: .heavy)).foregroundStyle(Theme.roseSoft) }
                }
            }
        }
        if !l.description.isEmpty {
            Text(l.description).font(.system(size: 34, design: .serif)).foregroundStyle(Theme.text.opacity(0.9)).lineLimit(4)
        }
    }
}

enum ShareCardRenderer {
    @MainActor
    static func render(_ content: ShareCardView.Content) async -> UIImage? {
        var ids: [(Int, String?)] = []
        switch content {
        case .entry(let e, _): ids = [(e.showId, e.posterPath)]
        case .list(let l): ids = l.sortedEntries.prefix(4).map { ($0.snapshot.showId, $0.snapshot.posterPath) }
        }
        var posters: [Int: UIImage] = [:]
        for (id, path) in ids {
            if let url = TMDBImage.url(path, size: "w500"), let result = try? await URLSession.shared.data(from: url), let img = UIImage(data: result.0) {
                posters[id] = img
            }
        }
        let renderer = ImageRenderer(content: ShareCardView(content: content, posters: posters))
        renderer.scale = 1
        return renderer.uiImage
    }
}

/// Toolbar/menu button that renders the card on demand and opens the share sheet.
struct ShareCardButton: View {
    let content: ShareCardView.Content
    let title: String
    @State private var image: UIImage?
    @State private var rendering = false

    var body: some View {
        Group {
            if let image {
                ShareLink(item: Image(uiImage: image), preview: SharePreview(title, image: Image(uiImage: image))) {
                    Image(systemName: "square.and.arrow.up")
                }
            } else {
                Button { Task { rendering = true; image = await ShareCardRenderer.render(content); rendering = false } } label: {
                    if rendering { ProgressView() } else { Image(systemName: "square.and.arrow.up") }
                }
            }
        }
        .accessibilityLabel("Share")
        .accessibilityIdentifier("shareButton")
        .task { if image == nil, !Theme.isUITest { image = await ShareCardRenderer.render(content) } }
    }
}
