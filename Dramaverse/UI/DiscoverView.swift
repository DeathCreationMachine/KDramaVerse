import SwiftUI

struct DiscoverView: View {
    @Environment(AppModel.self) private var model
    @State private var sections: [CatalogSection: [Drama]] = [:]
    @State private var query = ""
    @State private var results: [Drama] = []
    @State private var searching = false
    @State private var genre: Genre?
    @State private var genreResults: [Drama] = []
    @State private var loadError: String?

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 26) {
                if !model.catalog.isLive { DemoCatalogNotice() }
                if let loadError { ErrorBanner(message: loadError) }

                if !query.isEmpty {
                    searchResults
                } else {
                    if let hero = sections[.trending]?.first { HeroCard(drama: hero) }
                    genreChips
                    if let genre {
                        shelf("\(genre.name) Dramas", genreResults)
                    }
                    ForEach(CatalogSection.allCases, id: \.self) { section in
                        if let items = sections[section], !items.isEmpty {
                            shelf(section.title, section == .trending ? Array(items.dropFirst()) : items)
                        }
                    }
                }
                TMDBAttribution()
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 12)
        }
        .safeAreaInset(edge: .bottom) { BannerSlot().frame(maxWidth: .infinity) }
        .screenBackground()
        .navigationTitle("KDramaVerse")
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search K-dramas")
        .task { await load() }
        .task(id: query) { await search() }
        .task(id: genre) {
            guard let genre else { return }
            genreResults = (try? await model.catalog.byGenre(genre.id)) ?? []
        }
        .refreshable { await load() }
        .accessibilityIdentifier("discoverScreen")
    }

    private var genreChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(TMDBGenres.browsable) { g in
                    Button(g.name) { genre = genre == g ? nil : g }.buttonStyle(ChipStyle(selected: genre == g))
                }
            }
        }
    }

    @ViewBuilder private var searchResults: some View {
        if searching && results.isEmpty {
            ProgressView().frame(maxWidth: .infinity).padding(40)
        } else if results.isEmpty {
            EmptyState(symbol: "magnifyingglass", title: "No K-dramas found", message: "Try another title, actor-free keyword or the Korean name.")
        } else {
            VStack(spacing: 12) {
                ForEach(results) { d in
                    NavigationLink(value: Route.drama(d.id)) { DramaRow(drama: d) }.buttonStyle(.plain)
                }
            }
        }
    }

    private func shelf(_ title: String, _ items: [Drama]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: title)
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: 12) {
                    ForEach(items) { d in
                        NavigationLink(value: Route.drama(d.id)) {
                            VStack(alignment: .leading, spacing: 6) {
                                PosterView(showId: d.id, title: d.name, subtitle: d.originalName, posterPath: d.posterPath, width: 124)
                                Text(d.name).font(.footnote.weight(.semibold)).foregroundStyle(Theme.text).lineLimit(1)
                                HStack(spacing: 6) {
                                    if let v = d.voteAverage, v > 0 { RatingBadge(value: v) }
                                    if let y = d.year { Text(y).font(.caption).foregroundStyle(Theme.textDim) }
                                }
                            }
                            .frame(width: 124)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private func load() async {
        loadError = nil
        await withTaskGroup(of: (CatalogSection, [Drama]?).self) { group in
            for s in CatalogSection.allCases {
                group.addTask { [catalog = model.catalog] in (s, try? await catalog.section(s)) }
            }
            for await (s, items) in group {
                if let items { sections[s] = items } else { loadError = "Couldn't reach TMDB. Pull to retry." }
            }
        }
    }

    private func search() async {
        guard !query.isEmpty else { results = []; return }
        searching = true
        try? await Task.sleep(for: .milliseconds(300))   // debounce
        guard !Task.isCancelled else { return }
        results = (try? await model.catalog.search(query)) ?? []
        searching = false
    }
}

struct HeroCard: View {
    let drama: Drama
    var body: some View {
        NavigationLink(value: Route.drama(drama.id)) {
            ZStack(alignment: .bottomLeading) {
                Group {
                    if let url = TMDBImage.url(drama.backdropPath, size: "w780") {
                        AsyncImage(url: url) { $0.resizable().scaledToFill() } placeholder: { GeneratedPoster(showId: drama.id + 3, title: "", subtitle: nil) }
                    } else {
                        GeneratedPoster(showId: drama.id + 3, title: "", subtitle: nil)
                    }
                }
                .frame(height: 210).clipped()
                LinearGradient(colors: [.clear, Theme.plumDeep.opacity(0.95)], startPoint: .center, endPoint: .bottom)
                HStack(alignment: .bottom, spacing: 14) {
                    PosterView(showId: drama.id, title: drama.name, subtitle: drama.originalName, posterPath: drama.posterPath, width: 86)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("#1 TRENDING").font(.caption2.weight(.heavy)).kerning(1.2).foregroundStyle(Theme.gold)
                        Text(drama.name).font(Theme.title(24)).foregroundStyle(.white).lineLimit(2)
                        if let o = drama.originalName { Text(o).font(.subheadline).foregroundStyle(Theme.textDim) }
                        Text(drama.overview).font(.caption).foregroundStyle(Theme.text.opacity(0.85)).lineLimit(2)
                    }
                }
                .padding(14)
            }
            .frame(height: 250)
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Theme.stroke))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("heroCard")
    }
}

struct DramaRow: View {
    let drama: Drama
    var trailing: String? = nil
    var body: some View {
        HStack(spacing: 14) {
            PosterView(showId: drama.id, title: drama.name, subtitle: nil, posterPath: drama.posterPath, width: 64)
            VStack(alignment: .leading, spacing: 4) {
                Text(drama.name).font(.headline).foregroundStyle(Theme.text).lineLimit(1)
                if let o = drama.originalName, o != drama.name { Text(o).font(.subheadline).foregroundStyle(Theme.textDim) }
                HStack(spacing: 8) {
                    if let v = drama.voteAverage, v > 0 { RatingBadge(value: v) }
                    if let y = drama.year { Text(y).font(.caption).foregroundStyle(Theme.textDim) }
                }
                Text(drama.overview).font(.caption).foregroundStyle(Theme.textDim).lineLimit(2)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(Theme.textDim)
        }
        .padding(10)
        .card(16)
    }
}
