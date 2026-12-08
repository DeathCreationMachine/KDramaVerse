import SwiftUI

/// Home: Dramas (popular this week, friends, airing, genres, networks), popular Reviews, popular Lists and community Boards.
struct HomeView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        VStack(spacing: 0) {
            SegmentBar(items: HomeSegment.allCases, selection: $model.homeSegment) { $0.title }
                .padding(.vertical, 8)
            switch model.homeSegment {
            case .dramas: HomeDramas()
            case .reviews: PopularReviewsFeed()
            case .lists: PopularListsFeed()
            case .boards: CommunityView()
            }
        }
        .safeAreaInset(edge: .bottom) { BannerSlot().frame(maxWidth: .infinity) }
        .screenBackground()
        .navigationTitle("KDramaVerse")
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("discoverScreen")
    }
}

struct HomeDramas: View {
    @Environment(AppModel.self) private var model
    @State private var sections: [CatalogSection: [Drama]] = [:]
    @State private var friends: [TrendingDrama] = []
    @State private var loadError: String?

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 26) {
                if !model.catalog.isLive { DemoCatalogNotice() }
                if let loadError { ErrorBanner(message: loadError) }
                if let hero = sections[.trending]?.first { HeroCard(drama: hero) }
                if let items = sections[.trending], items.count > 1 { DramaShelf(title: "Popular this week", items: Array(items.dropFirst())) }
                if !friends.isEmpty { friendsShelf }
                if let items = sections[.airing], !items.isEmpty { DramaShelf(title: "New episodes airing", items: items, badge: "NEW EP") }
                BrowseChips()
                if let items = sections[.topRated], !items.isEmpty { DramaShelf(title: "Highest rated", items: items) }
                TMDBAttribution()
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 12)
        }
        .task(id: model.revision) { await load() }
        .refreshable { await load() }
    }

    private var friendsShelf: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "Trending with friends")
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: 12) {
                    ForEach(friends) { t in
                        VStack(alignment: .leading, spacing: 4) {
                            PosterLink(snapshot: t.snapshot, width: 100, caption: true)
                            Label("\(t.friends) friend\(t.friends == 1 ? "" : "s")", systemImage: "person.2.fill")
                                .font(.caption2.weight(.semibold)).foregroundStyle(Theme.roseSoft)
                        }
                    }
                }
            }
        }
        .accessibilityIdentifier("friendsShelf")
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
        if model.signedIn { friends = (try? await model.backend.trendingWithFriends()) ?? [] }
    }
}

struct DramaShelf: View {
    let title: String
    let items: [Drama]
    var badge: String? = nil
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: title)
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: 12) {
                    ForEach(items) { d in
                        NavigationLink(value: Route.drama(d.id)) {
                            VStack(alignment: .leading, spacing: 6) {
                                PosterView(showId: d.id, title: d.name, subtitle: d.originalName, posterPath: d.posterPath, width: 110)
                                    .overlay(alignment: .topLeading) {
                                        if let badge {
                                            Text(badge).font(.system(size: 9, weight: .heavy)).foregroundStyle(Theme.plumDeep)
                                                .padding(.horizontal, 6).padding(.vertical, 3).background(Theme.gold, in: Capsule()).padding(6)
                                        }
                                    }
                                Text(d.name).font(.footnote.weight(.semibold)).foregroundStyle(Theme.text).lineLimit(1)
                                if let y = d.year { Text(y).font(.caption).foregroundStyle(Theme.textDim) }
                            }
                            .frame(width: 110)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }
}

/// Genre, network and "by actor" entry points.
struct BrowseChips: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "Browse by")
            Text("GENRE").font(.caption2.weight(.heavy)).kerning(1).foregroundStyle(Theme.textDim)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(TMDBGenres.browsable) { g in
                        NavigationLink(value: Route.genre(g.id, g.name)) { Text(g.name) }.buttonStyle(ChipStyle(selected: false))
                    }
                }
            }
            Text("NETWORK").font(.caption2.weight(.heavy)).kerning(1).foregroundStyle(Theme.textDim)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(model.catalog.networks) { n in
                        NavigationLink(value: Route.network(n.id, n.name)) { Text(n.name) }.buttonStyle(ChipStyle(selected: false))
                    }
                }
            }
            Button { model.tab = .search; model.tabChanged(to: .search) } label: {
                Label("Find dramas by actor", systemImage: "person.crop.rectangle.stack").font(.subheadline.weight(.semibold))
            }
            .foregroundStyle(Theme.roseSoft)
        }
    }
}

struct PopularReviewsFeed: View {
    @Environment(AppModel.self) private var model
    @State private var reviews: [LogEntry]?
    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                SectionHeader(title: "Popular reviews this week")
                if let reviews {
                    if reviews.isEmpty { EmptyState(symbol: "text.quote", title: "No reviews yet", message: "Log a drama and write the first one.") }
                    ForEach(reviews) { ReviewCard(entry: $0) }
                } else { ProgressView().frame(maxWidth: .infinity).padding(40) }
            }
            .padding(16)
        }
        .task(id: model.revision) { reviews = (try? await model.backend.popularReviews(showId: nil)) ?? [] }
        .refreshable { reviews = (try? await model.backend.popularReviews(showId: nil)) ?? [] }
    }
}

struct PopularListsFeed: View {
    @Environment(AppModel.self) private var model
    @State private var lists: [CustomList]?
    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                SectionHeader(title: "Popular lists", action: "New list") { model.newList() }
                if let lists {
                    if lists.isEmpty { EmptyState(symbol: "list.star", title: "No lists yet", message: "Make the first ranked list.") }
                    ForEach(lists) { ListCard(list: $0) }
                } else { ProgressView().frame(maxWidth: .infinity).padding(40) }
            }
            .padding(16)
        }
        .task(id: model.revision) { lists = (try? await model.backend.popularLists(showId: nil)) ?? [] }
        .refreshable { lists = (try? await model.backend.popularLists(showId: nil)) ?? [] }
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
                        Text("#1 THIS WEEK").font(.caption2.weight(.heavy)).kerning(1.2).foregroundStyle(Theme.gold)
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
            PosterView(showId: drama.id, title: drama.name, subtitle: nil, posterPath: drama.posterPath, width: 56)
            VStack(alignment: .leading, spacing: 4) {
                Text(drama.name).font(.headline).foregroundStyle(Theme.text).lineLimit(1)
                if let o = drama.originalName, o != drama.name { Text(o).font(.subheadline).foregroundStyle(Theme.textDim) }
                HStack(spacing: 8) {
                    if let y = drama.year { Text(y).font(.caption).foregroundStyle(Theme.textDim) }
                    if let trailing { Text(trailing).font(.caption).foregroundStyle(Theme.roseSoft) }
                }
                if !drama.overview.isEmpty { Text(drama.overview).font(.caption).foregroundStyle(Theme.textDim).lineLimit(2) }
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(Theme.textDim)
        }
        .padding(10)
        .card(16)
    }
}

// MARK: - Browse (genre / network)

struct BrowseView: View {
    enum Kind: Hashable { case genre(Int), network(Int) }
    @Environment(AppModel.self) private var model
    let title: String
    let kind: Kind
    @State private var items: [Drama]?

    var body: some View {
        ScrollView {
            if let items {
                if items.isEmpty { EmptyState(symbol: "tv", title: "Nothing here yet", message: "Try another genre or network.") }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 100), spacing: 12)], spacing: 14) {
                    ForEach(items) { d in
                        NavigationLink(value: Route.drama(d.id)) {
                            VStack(alignment: .leading, spacing: 4) {
                                PosterView(showId: d.id, title: d.name, subtitle: d.originalName, posterPath: d.posterPath)
                                Text(d.name).font(.caption.weight(.semibold)).foregroundStyle(Theme.text).lineLimit(1)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(16)
            } else { ProgressView().frame(maxWidth: .infinity).padding(60) }
        }
        .screenBackground()
        .navigationTitle(title)
        .task {
            switch kind {
            case .genre(let id): items = (try? await model.catalog.byGenre(id)) ?? []
            case .network(let id): items = (try? await model.catalog.byNetwork(id)) ?? []
            }
        }
    }
}
