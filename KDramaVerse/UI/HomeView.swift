import SwiftUI

/// Home: Printed Seoul drama journal masthead, Lead Story, Banner Ad, Popular this week,
/// New episodes airing, Highly rated, Popular reviews, Popular lists, and Browse chips.
struct HomeView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        HomeDramas()
            .accessibilityIdentifier("discoverScreen")
            .screenBackground()
            .navigationBarHidden(true)
    }
}

struct HomeDramas: View {
    @Environment(AppModel.self) private var model
    @State private var sections: [CatalogSection: [Drama]] = [:]
    @State private var friends: [TrendingDrama] = []
    @State private var popularReviews: [LogEntry] = []
    @State private var popularLists: [CustomList] = []
    @State private var unreadCount: Int = 0
    @State private var loadError: String?

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: Theme.Space.l) {
                masthead
                if !model.catalog.isLive { DemoCatalogNotice() }
                if let loadError { ErrorBanner(message: loadError) }
                if let hero = sections[.trending]?.first { HeroCard(drama: hero) }
                BannerSlot().frame(maxWidth: .infinity)
                if let items = sections[.trending], items.count > 1 {
                    DramaShelf(title: "Popular this week", items: Array(items.dropFirst()))
                }
                if !friends.isEmpty { friendsShelf }
                if let items = sections[.airing], !items.isEmpty {
                    airingSection(items)
                }
                if let items = sections[.movies], !items.isEmpty {
                    DramaShelf(title: "Korean movies", items: items, badge: "FILM")
                }
                if let items = sections[.topRated], !items.isEmpty {
                    DramaShelf(title: "Highly rated", items: items)
                }
                if !popularReviews.isEmpty {
                    VStack(alignment: .leading, spacing: Theme.Space.s) {
                        SectionHeader(title: "Popular reviews")
                        ForEach(popularReviews.prefix(3)) { review in
                            ReviewCard(entry: review)
                        }
                    }
                }
                if !popularLists.isEmpty {
                    VStack(alignment: .leading, spacing: Theme.Space.s) {
                        SectionHeader(title: "Popular lists", action: "New list") { model.newList() }
                        ForEach(popularLists.prefix(3)) { list in
                            ListCard(list: list)
                        }
                    }
                }
                BrowseChips()
                TVmazeAttribution()
            }
            .padding(.horizontal, Theme.Space.m)
            .padding(.bottom, Theme.Space.xl)
        }
        .task(id: model.revision) { await load() }
        .refreshable { await load() }
    }

    private var masthead: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            HStack(alignment: .center) {
                Wordmark(height: 34)
                Spacer()
                Button {
                    if model.requireSignIn() { model.showLogPicker = true }
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(Theme.sealInk)
                        .frame(width: 44, height: 44)
                        .background(Theme.persimmon, in: Circle())
                }
                .accessibilityLabel("Log a drama")
                .accessibilityIdentifier("homeLogButton")

                Button {
                    if model.requireSignIn() { model.showNotifications = true }
                } label: {
                    ZStack(alignment: .topTrailing) {
                        Image(systemName: "bell")
                            .font(.system(size: 19))
                            .foregroundStyle(Theme.ink)
                            .frame(width: 44, height: 44)
                        if unreadCount > 0 {
                            Circle()
                                .fill(Theme.persimmon)
                                .frame(width: 9, height: 9)
                                .offset(x: -8, y: 8)
                        }
                    }
                }
                .accessibilityLabel("Notifications")
                .accessibilityIdentifier("notificationsButton")
            }
            Text("SEOUL DRAMA JOURNAL")
                .font(Theme.caption)
                .tracking(1.2)
                .foregroundStyle(Theme.inkSoft)
            Hairline()
            Hairline().padding(.top, 2)
        }
        .padding(.top, Theme.Space.s)
    }

    private func airingSection(_ items: [Drama]) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            SectionHeader(title: "New episodes")
            VStack(spacing: 0) {
                ForEach(items.prefix(6)) { drama in
                    airingRow(drama)
                    Hairline()
                }
            }
        }
    }

    private func airingRow(_ drama: Drama) -> some View {
        let isWatching = model.status(for: drama.id) == .watching
        return HStack(spacing: Theme.Space.m) {
            NavigationLink(value: Route.drama(drama.id)) {
                HStack(spacing: Theme.Space.m) {
                    PosterView(showId: drama.id, title: drama.name, subtitle: drama.originalName, posterPath: drama.posterPath, width: 40, showTitleOnFallback: false)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(drama.name)
                            .font(Theme.headline(15))
                            .foregroundStyle(Theme.ink)
                            .lineLimit(1)
                        Text(drama.year.map { "Airing · \($0)" } ?? "Airing this week")
                            .font(Theme.caption)
                            .foregroundStyle(Theme.inkSoft)
                    }
                }
            }
            .buttonStyle(.plain)
            Spacer()
            Button {
                let snap = DramaSnapshot(showId: drama.id, name: drama.name, posterPath: drama.posterPath, genres: (drama.genreIds ?? []).compactMap { GenreCatalog.tv[$0] }, totalEpisodes: 0, runtimeMinutes: 60, year: drama.year)
                model.setStatus(isWatching ? nil : .watching, snap)
            } label: {
                Image(systemName: isWatching ? "bell.fill" : "bell")
                    .font(.system(size: 17))
                    .foregroundStyle(isWatching ? Theme.persimmon : Theme.inkSoft)
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel(isWatching ? "Episode alerts on for \(drama.name)" : "Notify me about \(drama.name)")
        }
        .padding(.vertical, Theme.Space.xs)
    }

    private var friendsShelf: some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            SectionHeader(title: "Trending with friends")
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: Theme.Space.m) {
                    ForEach(friends) { t in
                        VStack(alignment: .leading, spacing: 4) {
                            PosterLink(snapshot: t.snapshot, width: 104, caption: true)
                            Text("Seen by \(t.friends) friend\(t.friends == 1 ? "" : "s")")
                                .font(.system(size: 11, weight: .medium)).foregroundStyle(Theme.persimmon)
                        }
                    }
                }
                .padding(.horizontal, Theme.Space.m)
            }
            .padding(.horizontal, -Theme.Space.m)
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
                if let items { sections[s] = items } else { loadError = "Couldn't reach the show database. Pull to retry." }
            }
        }
        async let rev = try? model.backend.popularReviews(showId: nil)
        async let lst = try? model.backend.popularLists(showId: nil)
        popularReviews = await rev ?? []
        popularLists = await lst ?? []
        if model.signedIn {
            async let fr = try? model.backend.trendingWithFriends()
            async let inc = try? model.backend.activity(.incoming)
            friends = await fr ?? []
            unreadCount = (await inc ?? []).count
        } else {
            friends = []
            unreadCount = 0
        }
    }
}

struct DramaShelf: View {
    let title: String
    let items: [Drama]
    var badge: String? = nil
    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            SectionHeader(title: title)
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: Theme.Space.m) {
                    ForEach(items) { d in
                        NavigationLink(value: Route.drama(d.id)) {
                            VStack(alignment: .leading, spacing: Theme.Space.xs) {
                                PosterView(showId: d.id, title: d.name, subtitle: d.originalName, posterPath: d.posterPath, width: 104)
                                    .overlay(alignment: .topLeading) {
                                        if let badge {
                                            Text(badge).font(.system(size: 9, weight: .bold)).tracking(0.8).foregroundStyle(Theme.sealInk)
                                                .padding(.horizontal, 5).padding(.vertical, 3).background(Theme.persimmon, in: RoundedRectangle(cornerRadius: 2)).padding(6)
                                        }
                                    }
                                Text(d.name).font(Theme.small).foregroundStyle(Theme.ink).lineLimit(1)
                                if let v = d.voteAverage, v > 0 {
                                    Text(String(format: "%.1f", v / 2.0))
                                        .font(Theme.tabular(11, weight: .semibold))
                                        .foregroundStyle(Theme.inkSoft)
                                }
                            }
                            .frame(width: 104, alignment: .leading)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, Theme.Space.m)
            }
            .padding(.horizontal, -Theme.Space.m)
        }
    }
}

/// Genre, network and "by actor" entry points.
struct BrowseChips: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            SectionHeader(title: "Browse by")
            Text("Genre").eyebrow()
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: Theme.Space.s) {
                    ForEach(GenreCatalog.browsable) { g in
                        NavigationLink(value: Route.genre(g.id, g.name)) { Text(g.name) }.buttonStyle(ChipStyle(selected: false))
                    }
                }
            }
            Text("Network").eyebrow()
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: Theme.Space.s) {
                    ForEach(model.catalog.networks) { n in
                        NavigationLink(value: Route.network(n.id, n.name)) { Text(n.name) }.buttonStyle(ChipStyle(selected: false))
                    }
                }
            }
            Button { model.tab = .search; model.tabChanged(to: .search) } label: {
                Text("Find dramas by actor →").font(.system(size: 14, weight: .semibold))
            }
            .foregroundStyle(Theme.persimmon)
        }
    }
}

/// Lead story: poster on left (118pt) with editorial serif headline, synopsis and stars.
struct HeroCard: View {
    let drama: Drama
    var body: some View {
        NavigationLink(value: Route.drama(drama.id)) {
            HStack(alignment: .top, spacing: Theme.Space.m) {
                PosterView(showId: drama.id, title: drama.name, subtitle: drama.originalName, posterPath: drama.posterPath, width: 118)
                VStack(alignment: .leading, spacing: Theme.Space.s) {
                    Text("THE LEAD STORY")
                        .font(Theme.microLabel)
                        .tracking(1.6)
                        .foregroundStyle(Theme.persimmon)
                    Text(drama.name)
                        .font(Theme.display(24))
                        .foregroundStyle(Theme.ink)
                        .multilineTextAlignment(.leading)
                        .lineLimit(3)
                        .minimumScaleFactor(0.85)
                    if !drama.overview.isEmpty {
                        Text(drama.overview)
                            .font(Theme.small)
                            .foregroundStyle(Theme.inkSoft)
                            .multilineTextAlignment(.leading)
                            .lineLimit(4)
                    }
                    if let v = drama.voteAverage, v > 0 {
                        HStack(spacing: Theme.Space.s) {
                            StarsView(rating10: Int((v).rounded()), size: 12)
                            Text(String(format: "%.1f", v / 2.0))
                                .font(Theme.tabular(12, weight: .semibold))
                                .foregroundStyle(Theme.inkSoft)
                        }
                    }
                }
                Spacer(minLength: 0)
            }
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("heroCard")
    }
}

struct DramaRow: View {
    @Environment(AppModel.self) private var model
    let drama: Drama
    var trailing: String? = nil
    var rank: Int? = nil

    var body: some View {
        HStack(spacing: Theme.Space.m) {
            if let rank {
                Text("\(rank)")
                    .font(Theme.tabular(18, weight: .bold))
                    .foregroundStyle(Theme.persimmon)
                    .frame(width: 28)
            }
            PosterView(showId: drama.id, title: drama.name, subtitle: drama.originalName, posterPath: drama.posterPath, width: 46, showTitleOnFallback: false)
            VStack(alignment: .leading, spacing: 3) {
                Text(drama.name)
                    .font(Theme.headline(16))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(2)
                if let o = drama.originalName, o != drama.name {
                    Text("\(o)\(drama.year.map { " · \($0)" } ?? "")")
                        .font(Theme.caption)
                        .foregroundStyle(Theme.inkSoft)
                        .lineLimit(1)
                } else if let y = drama.year {
                    Text(y).font(Theme.caption).foregroundStyle(Theme.inkSoft)
                }
                HStack(spacing: Theme.Space.s) {
                    if let v = drama.voteAverage, v > 0 {
                        StarsView(rating10: Int(v.rounded()), size: 11)
                        Text(String(format: "%.1f", v / 2.0))
                            .font(Theme.tabular(12, weight: .semibold))
                            .foregroundStyle(Theme.inkSoft)
                    }
                    if model.status(for: drama.id) == .completed {
                        Image(systemName: "eye.fill").font(.system(size: 11)).foregroundStyle(Theme.sage)
                    } else if model.status(for: drama.id) == .planToWatch {
                        Image(systemName: "clock.fill").font(.system(size: 11)).foregroundStyle(Theme.ochre)
                    }
                    if let trailing {
                        Text(trailing).font(Theme.caption).foregroundStyle(Theme.persimmon)
                    }
                }
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Theme.inkSoft)
        }
        .padding(.vertical, Theme.Space.s)
        .overlay(alignment: .bottom) { Hairline() }
        .contentShape(Rectangle())
    }
}

// MARK: - In-app Notification Center Sheet

struct NotificationCenterSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var items: [ActivityItem]?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if let items {
                        if items.isEmpty {
                            EmptyState(symbol: "bell.slash", title: "Nothing yet",
                                       message: "Episode alerts, likes, comments and new followers will land here.")
                        }
                        ForEach(items) { item in
                            HStack(alignment: .top, spacing: Theme.Space.m) {
                                Circle()
                                    .fill(Theme.persimmon)
                                    .frame(width: 8, height: 8)
                                    .padding(.top, 6)
                                ActivityRow(item: item)
                            }
                            .padding(.vertical, Theme.Space.s)
                            Hairline()
                        }
                    } else {
                        ProgressView().frame(maxWidth: .infinity).padding(40)
                    }
                }
                .padding(.horizontal, Theme.Space.m)
            }
            .screenBackground()
            .navigationTitle("Notifications")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .task {
                items = (try? await model.backend.activity(.incoming)) ?? []
            }
        }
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
                LazyVGrid(columns: [GridItem(.flexible(), spacing: Theme.Space.m),
                                    GridItem(.flexible(), spacing: Theme.Space.m),
                                    GridItem(.flexible(), spacing: Theme.Space.m)],
                          spacing: Theme.Space.m) {
                    ForEach(items) { d in
                        NavigationLink(value: Route.drama(d.id)) {
                            VStack(alignment: .leading, spacing: Theme.Space.xs) {
                                PosterView(showId: d.id, title: d.name, subtitle: d.originalName, posterPath: d.posterPath)
                                Text(d.name).font(Theme.caption).foregroundStyle(Theme.ink).lineLimit(1)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(Theme.Space.m)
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
