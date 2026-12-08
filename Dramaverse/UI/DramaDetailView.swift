import SwiftUI

struct DramaDetailView: View {
    @Environment(AppModel.self) private var model
    let showId: Int
    @State private var detail: DramaDetail?
    @State private var season: SeasonDetail?
    @State private var seasonNumber = 1
    @State private var popular: [LogEntry] = []
    @State private var friends: [LogEntry] = []
    @State private var histogram = RatingHistogram.empty
    @State private var lists: [CustomList] = []
    @State private var threads: [ForumThread] = []
    @State private var error: String?
    @State private var expanded = false

    var body: some View {
        ScrollView {
            if let d = detail {
                VStack(alignment: .leading, spacing: 22) {
                    header(d)
                    actions(d)
                    if let next = d.nextEpisodeToAir { nextEpisode(next) }
                    overview(d)
                    ratingsSection(d)
                    cast(d)
                    reviewSection(d)
                    listsSection(d)
                    episodes(d)
                    discussionSection(d)
                    TMDBAttribution()
                }
                .padding(.bottom, 16)
            } else if let error {
                EmptyState(symbol: "wifi.exclamationmark", title: "Couldn't load this drama", message: error).padding(.top, 80)
            } else {
                ProgressView().frame(maxWidth: .infinity).padding(.top, 120)
            }
        }
        .safeAreaInset(edge: .bottom) { BannerSlot().frame(maxWidth: .infinity) }
        .screenBackground()
        .navigationBarTitleDisplayMode(.inline)
        .navigationTitle(detail?.name ?? "")
        .task { await load() }
        .task(id: model.revision) { await loadSocial() }
        .toolbar {
            if let d = detail {
                ToolbarItem(placement: .primaryAction) {
                    Button { model.openLog(d.snapshot) } label: { Image(systemName: "plus.circle.fill") }
                        .accessibilityLabel("Log or review").accessibilityIdentifier("logButton")
                }
            }
        }
        .accessibilityIdentifier("detailScreen")
    }

    // MARK: Sections

    private func header(_ d: DramaDetail) -> some View {
        ZStack(alignment: .bottomLeading) {
            Group {
                if let url = TMDBImage.url(d.backdropPath, size: "w780") {
                    AsyncImage(url: url) { $0.resizable().scaledToFill() } placeholder: { GeneratedPoster(showId: d.id + 3, title: "", subtitle: nil) }
                } else {
                    GeneratedPoster(showId: d.id + 3, title: "", subtitle: nil)
                }
            }
            .frame(height: 230).frame(maxWidth: .infinity).clipped()
            .overlay(LinearGradient(colors: [.clear, Theme.plumDeep], startPoint: .top, endPoint: .bottom))

            HStack(alignment: .bottom, spacing: 16) {
                PosterView(showId: d.id, title: d.name, subtitle: d.originalName, posterPath: d.posterPath, width: 110)
                    .shadow(color: .black.opacity(0.5), radius: 12, y: 6)
                VStack(alignment: .leading, spacing: 5) {
                    Text(d.name).font(Theme.title(26)).foregroundStyle(Theme.text).lineLimit(3).minimumScaleFactor(0.7)
                    if let o = d.originalName, o != d.name { Text(o).font(.headline).foregroundStyle(Theme.roseSoft) }
                    Text(metaLine(d)).font(.caption).foregroundStyle(Theme.textDim)
                    if let v = d.voteAverage, v > 0 { RatingBadge(value: v, label: "TMDB") }
                }
                .padding(.bottom, 4)
            }
            .padding(.horizontal, 16)
            .offset(y: 50)
        }
        .padding(.bottom, 50)
    }

    private func metaLine(_ d: DramaDetail) -> String {
        var parts: [String] = []
        if let y = d.year { parts.append(y) }
        if let n = d.numberOfEpisodes { parts.append("\(n) eps") }
        parts.append("\(d.runtimeMinutes) min")
        if let net = d.networks?.first?.name { parts.append(net) }
        if let s = d.status { parts.append(s == "Returning Series" ? "Airing" : s) }
        return parts.joined(separator: " · ")
    }

    private func actions(_ d: DramaDetail) -> some View {
        let current = model.status(for: d.id)
        let rating = model.ratings[d.id]
        let watched = current == .completed || model.diary.contains { $0.showId == d.id && $0.episodeNumber == nil }
        return VStack(alignment: .leading, spacing: 14) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(d.genres) { g in
                        NavigationLink(value: Route.genre(g.id, g.name)) {
                            Text(g.name).font(.caption.weight(.semibold)).foregroundStyle(Theme.textDim).padding(.horizontal, 10).padding(.vertical, 5).background(Theme.card, in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                    ForEach(d.networks ?? []) { n in
                        NavigationLink(value: Route.network(n.id, n.name)) {
                            Label(n.name, systemImage: "tv").font(.caption.weight(.semibold)).foregroundStyle(Theme.roseSoft).padding(.horizontal, 10).padding(.vertical, 5).background(Theme.card, in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            VStack(spacing: 14) {
                HStack(spacing: 0) {
                    actionButton(watched ? "eye.fill" : "eye", watched ? "Watched" : "Watch", watched ? Theme.lavender : Theme.textDim, id: "watchedButton") {
                        model.setStatus(watched ? nil : .completed, d.snapshot)
                    }
                    actionButton(rating?.liked == true ? "heart.fill" : "heart", "Like", rating?.liked == true ? Theme.rose : Theme.textDim, id: "likeDrama") {
                        model.setRating(d.snapshot, rating: rating?.rating, liked: !(rating?.liked ?? false))
                    }
                    actionButton(current == .planToWatch ? "bookmark.fill" : "bookmark", "Watchlist", current == .planToWatch ? Theme.gold : Theme.textDim, id: "watchlistButton") {
                        model.setStatus(current == .planToWatch ? nil : .planToWatch, d.snapshot)
                    }
                }
                Divider().overlay(Theme.stroke)
                VStack(spacing: 6) {
                    Text(rating?.rating == nil ? "Rate" : "Rated").font(.caption.weight(.semibold)).foregroundStyle(Theme.textDim)
                    StarPicker(rating10: Binding(get: { model.ratings[d.id]?.rating },
                                                 set: { model.setRating(d.snapshot, rating: $0, liked: model.ratings[d.id]?.liked ?? false) }),
                               starSize: 30)
                }
                Divider().overlay(Theme.stroke)
                HStack(spacing: 10) {
                    Button { model.openLog(d.snapshot) } label: {
                        Label("Review or log", systemImage: "square.and.pencil").font(.subheadline.weight(.bold))
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    .accessibilityIdentifier("reviewOrLog")
                    Menu {
                        ForEach(WatchStatus.allCases) { s in
                            Button { model.setStatus(s, d.snapshot) } label: { Label(s.title, systemImage: current == s ? "checkmark" : s.symbol) }
                        }
                        if current != nil {
                            Divider()
                            Button(role: .destructive) { model.setStatus(nil, d.snapshot) } label: { Label("Clear status", systemImage: "trash") }
                        }
                    } label: {
                        Image(systemName: current?.symbol ?? "play.tv").font(.headline).foregroundStyle(Theme.text)
                            .frame(width: 46, height: 46).background(Theme.elevated, in: Circle())
                    }
                    .accessibilityLabel(current.map { "Status: \($0.title)" } ?? "Track status")
                    .accessibilityIdentifier("statusMenu")
                    Menu {
                        Button { model.newList(with: d.snapshot) } label: { Label("New list…", systemImage: "plus") }
                        ForEach(model.lists) { list in
                            Button("\(list.emoji ?? "📁") \(list.name)") {
                                model.run { try await model.backend.addToList(id: list.id, snapshot: d.snapshot); await model.reloadLists(); model.revision += 1 }
                            }
                        }
                    } label: {
                        Image(systemName: "text.badge.plus").font(.headline).foregroundStyle(Theme.text)
                            .frame(width: 46, height: 46).background(Theme.elevated, in: Circle())
                    }
                    .accessibilityLabel("Add to list")
                }
            }
            .padding(14).card()
        }
        .padding(.horizontal, 16)
    }

    private func actionButton(_ symbol: String, _ title: String, _ color: Color, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: symbol).font(.system(size: 26)).foregroundStyle(color)
                Text(title).font(.caption.weight(.semibold)).foregroundStyle(Theme.textDim)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(id)
    }

    private func ratingsSection(_ d: DramaDetail) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "Ratings")
            RatingHistogramView(histogram: histogram)
        }
        .padding(.horizontal, 16)
    }

    private func nextEpisode(_ e: Episode) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "bell.badge.fill").font(.title2).foregroundStyle(Theme.rose)
            VStack(alignment: .leading, spacing: 2) {
                Text("Next: Episode \(e.episodeNumber)").font(.headline).foregroundStyle(Theme.text)
                Text(e.airDateValue.map { "Airs \($0.formatted(.dateTime.weekday(.wide).month().day()))" } ?? "Air date TBA")
                    .font(.subheadline).foregroundStyle(Theme.textDim)
            }
            Spacer()
            if model.status(for: showId) == .watching {
                Label("Alerts on", systemImage: "checkmark").font(.caption.weight(.bold)).foregroundStyle(Theme.gold)
            } else {
                Text("Add to Watching for alerts").font(.caption2).foregroundStyle(Theme.textDim).multilineTextAlignment(.trailing).frame(width: 90)
            }
        }
        .padding(14).card()
        .padding(.horizontal, 16)
    }

    private func overview(_ d: DramaDetail) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionHeader(title: "Story")
            Text(d.overview.isEmpty ? "No synopsis yet." : d.overview)
                .font(.body).foregroundStyle(Theme.text.opacity(0.9)).lineLimit(expanded ? nil : 4)
                .onTapGesture { withAnimation { expanded.toggle() } }
        }
        .padding(.horizontal, 16)
    }

    @ViewBuilder private func cast(_ d: DramaDetail) -> some View {
        if let cast = d.credits?.cast, !cast.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                SectionHeader(title: "Cast").padding(.horizontal, 16)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(alignment: .top, spacing: 14) {
                        ForEach(cast.prefix(15)) { c in
                            NavigationLink(value: Route.person(c.id)) {
                            VStack(spacing: 6) {
                                Group {
                                    if let url = TMDBImage.url(c.profilePath, size: "w185") {
                                        AsyncImage(url: url) { $0.resizable().scaledToFill() } placeholder: { Theme.elevated }
                                    } else {
                                        ZStack { Theme.elevated; Text(String(c.name.prefix(1))).font(Theme.title(24)).foregroundStyle(Theme.roseSoft) }
                                    }
                                }
                                .frame(width: 70, height: 70).clipShape(Circle())
                                Text(c.name).font(.caption.weight(.semibold)).foregroundStyle(Theme.text).lineLimit(1)
                                if let ch = c.character { Text(ch).font(.caption2).foregroundStyle(Theme.textDim).lineLimit(1) }
                            }
                            .frame(width: 84)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 16)
                }
            }
        }
    }

    private func episodes(_ d: DramaDetail) -> some View {
        let eps = season?.episodes ?? []
        let watchedCount = eps.filter { model.isWatched($0, showId: d.id) }.count
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Episodes").font(Theme.title(21)).foregroundStyle(Theme.text)
                Spacer()
                if d.realSeasons.count > 1 {
                    Picker("Season", selection: $seasonNumber) {
                        ForEach(d.realSeasons) { s in Text(s.name).tag(s.seasonNumber) }
                    }
                    .tint(Theme.roseSoft)
                }
            }
            if !eps.isEmpty {
                HStack {
                    ProgressView(value: Double(watchedCount), total: Double(max(eps.count, 1))).tint(Theme.rose)
                    Text("\(watchedCount)/\(eps.count)").font(.caption.monospacedDigit()).foregroundStyle(Theme.textDim)
                }
                let aired = eps.filter(\.hasAired)
                if !aired.isEmpty, aired.contains(where: { !model.isWatched($0, showId: d.id) }) {
                    Button("Mark all aired episodes watched") { model.toggleWatched(aired, snapshot: d.snapshot, watched: true) }
                        .font(.subheadline.weight(.semibold)).foregroundStyle(Theme.roseSoft)
                }
            }
            VStack(spacing: 0) {
                ForEach(eps) { e in
                    episodeRow(e, d)
                    if e.id != eps.last?.id { Divider().overlay(Theme.stroke) }
                }
            }
            .card()
        }
        .padding(.horizontal, 16)
        .task(id: seasonNumber) {
            season = try? await model.catalog.season(showId: d.id, number: seasonNumber)
        }
    }

    private func episodeRow(_ e: Episode, _ d: DramaDetail) -> some View {
        let watched = model.isWatched(e, showId: d.id)
        return HStack(spacing: 12) {
            Text("\(e.episodeNumber)").font(.headline.monospacedDigit()).foregroundStyle(Theme.roseSoft).frame(width: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(e.name).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text).lineLimit(1)
                Text(airText(e)).font(.caption).foregroundStyle(e.hasAired ? Theme.textDim : Theme.gold)
            }
            Spacer()
            if e.hasAired {
                Button { model.openLog(d.snapshot, season: e.seasonNumber, episode: e.episodeNumber) } label: {
                    Image(systemName: "square.and.pencil").font(.body).foregroundStyle(Theme.textDim)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Log episode \(e.episodeNumber)")
            }
            Button { model.toggleWatched([e], snapshot: d.snapshot, watched: !watched) } label: {
                Image(systemName: watched ? "checkmark.circle.fill" : "circle")
                    .font(.title2).foregroundStyle(watched ? Theme.rose : Theme.textDim)
            }
            .disabled(!e.hasAired && !watched)
            .opacity(!e.hasAired && !watched ? 0.35 : 1)
            .accessibilityLabel(watched ? "Mark episode \(e.episodeNumber) unwatched" : "Mark episode \(e.episodeNumber) watched")
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
    }

    private func airText(_ e: Episode) -> String {
        guard let date = e.airDateValue else { return "Air date TBA" }
        let s = date.formatted(.dateTime.month(.abbreviated).day().year())
        return e.hasAired ? "Aired \(s)" + (e.runtime.map { " · \($0) min" } ?? "") : "Airs \(s)"
    }

    private func reviewSection(_ d: DramaDetail) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            if !friends.isEmpty {
                SectionHeader(title: "Friends")
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 14) {
                        ForEach(friends.prefix(12)) { e in
                            NavigationLink(value: Route.review(e.id)) {
                                VStack(spacing: 4) {
                                    AvatarView(profile: e.author, size: 40)
                                    StarsView(rating10: e.rating, size: 9)
                                    if e.liked { Image(systemName: "heart.fill").font(.system(size: 9)).foregroundStyle(Theme.rose) }
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            SectionHeader(title: "Popular reviews", action: popular.isEmpty ? nil : "All") {
                model.push(.showReviews(showId: d.id, showName: d.name))
            }
            if popular.isEmpty {
                Text("No reviews yet. Log it and write the first one.").font(.subheadline).foregroundStyle(Theme.textDim)
            }
            ForEach(popular.prefix(3)) { ReviewCard(entry: $0, showPoster: false) }
        }
        .padding(.horizontal, 16)
    }

    @ViewBuilder private func listsSection(_ d: DramaDetail) -> some View {
        if !lists.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                SectionHeader(title: "Popular lists")
                ForEach(lists.prefix(3)) { ListCard(list: $0) }
            }
            .padding(.horizontal, 16)
        }
    }

    private func discussionSection(_ d: DramaDetail) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "Discussion", action: "See all") {
                model.push(.showThreads(showId: d.id, showName: d.name))
            }
            if threads.isEmpty {
                Text("No threads yet. Start the conversation in Community.").font(.subheadline).foregroundStyle(Theme.textDim)
            }
            ForEach(threads.prefix(3)) { t in
                NavigationLink(value: Route.thread(t)) { ThreadRow(thread: t, showBoard: false) }.buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 16)
    }

    // MARK: Loading

    private func load() async {
        do {
            let d = try await model.catalog.detail(id: showId)
            detail = d
            seasonNumber = d.realSeasons.first?.seasonNumber ?? 1
        } catch {
            self.error = error.localizedDescription
        }
        threads = (try? await model.backend.threads(boardId: nil, showId: showId)) ?? []
    }

    private func loadSocial() async {
        async let h = try? model.backend.histogram(showId: showId)
        async let p = try? model.backend.popularReviews(showId: showId)
        async let l = try? model.backend.popularLists(showId: showId)
        histogram = await h ?? .empty
        popular = await p ?? []
        lists = await l ?? []
        if model.signedIn {
            friends = (try? await model.backend.friendsReviews(showId: showId)) ?? []
            await model.refreshRating(showId)
        }
    }
}
