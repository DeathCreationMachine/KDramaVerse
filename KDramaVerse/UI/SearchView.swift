import SwiftUI

enum DiscoverSort: String, CaseIterable {
    case popularity = "Popularity"
    case rating = "Rating"
    case year = "Year"
    case title = "Title"
}

enum MediaFilter: String, CaseIterable {
    case all = "All"
    case dramas = "Dramas"
    case movies = "Movies"
}

/// Discover: journal-styled catalog explorer with search (dramas, cast, members),
/// genre & status filter chips, sort menu, and 3-column poster grid / list toggle.
struct SearchView: View {
    @Environment(AppModel.self) private var model
    @State private var query = ""
    @State private var mediaFilter: MediaFilter = .all
    @State private var selectedGenre: Genre? = nil
    @State private var airingOnly = false
    @State private var sort: DiscoverSort = .popularity
    @State private var gridMode = true

    @State private var catalogDramas: [Drama] = []
    @State private var searchDramas: [Drama] = []
    @State private var people: [Person] = []
    @State private var members: [PublicProfile] = []
    @State private var loading = false

    private var isSearching: Bool { !query.trimmingCharacters(in: .whitespaces).isEmpty }

    private var displayedDramas: [Drama] {
        var list = isSearching ? searchDramas : catalogDramas
        switch mediaFilter {
        case .all: break
        case .dramas: list = list.filter { !$0.isMovie }
        case .movies: list = list.filter { $0.isMovie }
        }
        if let selectedGenre, isSearching {
            list = list.filter { ($0.genreIds ?? []).contains(selectedGenre.id) }
        }
        switch sort {
        case .popularity: break
        case .rating: list.sort { ($0.voteAverage ?? 0) > ($1.voteAverage ?? 0) }
        case .year: list.sort { ($0.year ?? "") > ($1.year ?? "") }
        case .title: list.sort { $0.name < $1.name }
        }
        return list
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Space.m) {
                filterBar
                if loading {
                    ProgressView().frame(maxWidth: .infinity).padding(40)
                } else {
                    if !people.isEmpty {
                        SectionHeader(title: "Cast & People")
                        ForEach(people.prefix(5)) { p in
                            NavigationLink(value: Route.person(p.id)) {
                                PersonRow(name: p.name, path: p.profilePath, detail: p.knownForDepartment)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    if !members.isEmpty {
                        SectionHeader(title: "Members")
                        ForEach(members.prefix(5)) { m in
                            MemberRow(profile: m)
                            Hairline()
                        }
                    }
                    SectionHeader(title: "\(displayedDramas.count) \(mediaFilter == .movies ? "movies" : (mediaFilter == .dramas ? "dramas" : "titles"))")
                    if displayedDramas.isEmpty {
                        EmptyState(symbol: "magnifyingglass", title: "No titles match",
                                   message: "Loosen a filter or try a title, Korean title, or actor's name.")
                    } else if gridMode {
                        LazyVGrid(columns: [GridItem(.flexible(), spacing: Theme.Space.m),
                                            GridItem(.flexible(), spacing: Theme.Space.m),
                                            GridItem(.flexible(), spacing: Theme.Space.m)],
                                  spacing: Theme.Space.m) {
                            ForEach(displayedDramas) { drama in
                                NavigationLink(value: Route.drama(drama.id)) {
                                    VStack(alignment: .leading, spacing: Theme.Space.xs) {
                                        PosterView(showId: drama.id, title: drama.name, subtitle: drama.originalName, posterPath: drama.posterPath)
                                        if let v = drama.voteAverage, v > 0 {
                                            Text(String(format: "%.1f", v / 2.0))
                                                .font(Theme.tabular(11, weight: .semibold))
                                                .foregroundStyle(Theme.inkSoft)
                                        }
                                    }
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    } else {
                        VStack(spacing: 0) {
                            ForEach(displayedDramas) { drama in
                                NavigationLink(value: Route.drama(drama.id)) {
                                    DramaRow(drama: drama)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
                BannerSlot().frame(maxWidth: .infinity)
            }
            .padding(.horizontal, Theme.Space.m)
            .padding(.bottom, Theme.Space.xl)
        }
        .screenBackground()
        .navigationTitle("Discover")
        .searchable(text: $query, prompt: "Dramas, movies, people, members")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { gridMode.toggle() } label: {
                    Image(systemName: gridMode ? "list.bullet" : "square.grid.3x3")
                }
                .accessibilityLabel(gridMode ? "Show as list" : "Show as grid")
            }
        }
        .task(id: "\(mediaFilter.rawValue)|\(selectedGenre?.id ?? -1)|\(airingOnly)") { await loadBrowse() }
        .task(id: query) { await runSearch() }
        .onAppear {
            if model.scenario == "search" && query.isEmpty { query = "the" }
            if model.scenario == "movies-discover" { mediaFilter = .movies }
        }
        .accessibilityIdentifier("searchScreen")
    }

    private var filterBar: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            HStack(spacing: Theme.Space.s) {
                ForEach(MediaFilter.allCases, id: \.self) { option in
                    Button(option.rawValue) {
                        mediaFilter = option
                        if option == .movies { airingOnly = false }
                    }
                    .buttonStyle(ChipStyle(selected: mediaFilter == option))
                }
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: Theme.Space.s) {
                    Button("All genres") { selectedGenre = nil }
                        .buttonStyle(ChipStyle(selected: selectedGenre == nil))
                    ForEach(GenreCatalog.browsable) { genre in
                        Button(genre.name) {
                            selectedGenre = (selectedGenre?.id == genre.id) ? nil : genre
                        }
                        .buttonStyle(ChipStyle(selected: selectedGenre?.id == genre.id))
                    }
                }
            }
            HStack(spacing: Theme.Space.s) {
                if mediaFilter != .movies {
                    Button("Airing") { airingOnly.toggle() }
                        .buttonStyle(ChipStyle(selected: airingOnly))
                }
                Spacer()
                Menu {
                    ForEach(DiscoverSort.allCases, id: \.self) { option in
                        Button(option.rawValue) { sort = option }
                    }
                } label: {
                    Label(sort.rawValue, systemImage: "arrow.up.arrow.down")
                        .font(Theme.small)
                        .foregroundStyle(Theme.persimmon)
                        .frame(minHeight: 36)
                }
            }
        }
    }

    private func loadBrowse() async {
        guard !isSearching else { return }
        loading = true
        defer { loading = false }
        if let genre = selectedGenre {
            catalogDramas = (try? await model.catalog.byGenre(genre.id)) ?? []
        } else if mediaFilter == .movies {
            catalogDramas = (try? await model.catalog.section(.movies)) ?? []
        } else if airingOnly {
            catalogDramas = (try? await model.catalog.section(.airing)) ?? []
        } else {
            async let t = try? model.catalog.section(.trending)
            async let m = try? model.catalog.section(.movies)
            async let r = try? model.catalog.section(.topRated)
            var seen = Set<Int>()
            var combined: [Drama] = []
            for d in ((await t ?? []) + (await m ?? []) + (await r ?? [])) where seen.insert(d.id).inserted {
                combined.append(d)
            }
            catalogDramas = combined
        }
    }

    private func runSearch() async {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else {
            searchDramas = []; people = []; members = []
            if catalogDramas.isEmpty { await loadBrowse() }
            return
        }
        loading = true
        try? await Task.sleep(for: .milliseconds(250))
        guard !Task.isCancelled else { return }
        async let d = try? model.catalog.search(q)
        async let p = try? model.catalog.searchPeople(q)
        async let m = try? model.backend.searchMembers(q)
        searchDramas = await d ?? []
        people = await p ?? []
        members = await m ?? []
        loading = false
    }
}

struct PersonRow: View {
    let name: String
    let path: String?
    var detail: String?
    var body: some View {
        HStack(spacing: Theme.Space.m) {
            PersonPhoto(name: name, path: path, size: 44)
            VStack(alignment: .leading, spacing: 2) {
                Text(name).font(Theme.headline(16)).foregroundStyle(Theme.ink)
                if let detail { Text(detail).font(Theme.caption).foregroundStyle(Theme.inkSoft) }
            }
            Spacer()
            Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.inkSoft)
        }
        .padding(.vertical, Theme.Space.s)
        .overlay(alignment: .bottom) { Hairline() }
    }
}

struct PersonPhoto: View {
    let name: String
    let path: String?
    var size: CGFloat = 70
    var body: some View {
        Group {
            if let url = ShowImage.url(path) {
                AsyncImage(url: url) { $0.resizable().scaledToFill() } placeholder: { Theme.surface }
            } else {
                ZStack {
                    Theme.surface
                    Text(String(name.prefix(1)).uppercased())
                        .font(.system(size: size * 0.4, weight: .bold, design: .serif))
                        .foregroundStyle(Theme.ink)
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .overlay(Circle().strokeBorder(Theme.hairline, lineWidth: 1))
        .accessibilityHidden(true)
    }
}

/// An actor's K-drama filmography.
struct PersonView: View {
    @Environment(AppModel.self) private var model
    let personId: Int
    @State private var person: PersonDetail?
    @State private var error: String?

    var body: some View {
        ScrollView {
            if let p = person {
                VStack(alignment: .leading, spacing: Theme.Space.m) {
                    HStack(spacing: Theme.Space.m) {
                        PersonPhoto(name: p.name, path: p.profilePath, size: 88)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(p.name).font(Theme.display(26)).foregroundStyle(Theme.ink)
                            if let d = p.knownForDepartment { Text(d).font(Theme.small).foregroundStyle(Theme.persimmon) }
                            if let b = p.placeOfBirth { Text(b).font(Theme.caption).foregroundStyle(Theme.inkSoft) }
                        }
                    }
                    if let bio = p.biography, !bio.isEmpty {
                        Text(bio).font(Theme.reading(15)).foregroundStyle(Theme.ink).lineSpacing(3).lineLimit(6)
                    }
                    SectionHeader(title: "K-dramas")
                    let dramas = p.dramas
                    if dramas.isEmpty {
                        Text("No Korean series found.").font(Theme.small).foregroundStyle(Theme.inkSoft)
                    }
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: Theme.Space.m),
                                        GridItem(.flexible(), spacing: Theme.Space.m),
                                        GridItem(.flexible(), spacing: Theme.Space.m)],
                              spacing: Theme.Space.m) {
                        ForEach(dramas) { d in
                            NavigationLink(value: Route.drama(d.id)) {
                                VStack(alignment: .leading, spacing: Theme.Space.xs) {
                                    PosterView(showId: d.id, title: d.name, subtitle: d.originalName, posterPath: d.posterPath)
                                    Text(d.name).font(Theme.caption).foregroundStyle(Theme.ink).lineLimit(1)
                                    if let y = d.year { Text(y).font(Theme.tabular(11)).foregroundStyle(Theme.inkSoft) }
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    TVmazeAttribution()
                }
                .padding(Theme.Space.m)
            } else if let error {
                EmptyState(symbol: "person.crop.circle.badge.exclamationmark", title: "Couldn't load", message: error).padding(.top, 60)
            } else { ProgressView().frame(maxWidth: .infinity).padding(80) }
        }
        .screenBackground()
        .navigationTitle(person?.name ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            do { person = try await model.catalog.person(id: personId) } catch { self.error = error.localizedDescription }
        }
    }
}
