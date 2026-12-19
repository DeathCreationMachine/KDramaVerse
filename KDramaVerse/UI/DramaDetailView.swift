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
                VStack(alignment: .leading, spacing: 30) {
                    header(d)
                    actions(d)
                    if !d.isMovie, let next = d.nextEpisodeToAir { nextEpisode(next) }
                    overview(d)
                    ratingsSection(d)
                    cast(d)
                    reviewSection(d)
                    listsSection(d)
                    if !d.isMovie { episodes(d) }
                    discussionSection(d)
                    TVmazeAttribution()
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
                    Button { model.openLog(d.snapshot) } label: { Image(systemName: "plus") }
                        .accessibilityLabel("Log or review").accessibilityIdentifier("logButton")
                }
            }
        }
        .accessibilityIdentifier("detailScreen")
    }

    // MARK: Sections

    private func header(_ d: DramaDetail) -> some View {
        HStack(alignment: .top, spacing: 18) {
            PosterView(showId: d.id, title: d.name, subtitle: d.originalName, posterPath: d.posterPath, width: 150)
            VStack(alignment: .leading, spacing: 8) {
                Text(metaLine(d)).eyebrow().fixedSize(horizontal: false, vertical: true)
                Text(d.name).font(Theme.display(32, relativeTo: .largeTitle)).foregroundStyle(Theme.text)
                    .fixedSize(horizontal: false, vertical: true)
                if let o = d.originalName, o != d.name { Text(o).font(Theme.displayItalic(19)).foregroundStyle(Theme.accent) }
                if d.isMovie, let dir = d.director, !dir.isEmpty {
                    Text("Directed by \(dir)").font(Theme.small).foregroundStyle(Theme.inkSoft)
                }
                if let v = d.voteAverage, v > 0 { RatingBadge(value: v, label: d.isMovie ? "Film" : "TVmaze").padding(.top, 2) }
            }
        }
        .padding(.horizontal, 16).padding(.top, 12)
    }

    private func metaLine(_ d: DramaDetail) -> String {
        var parts: [String] = []
        if d.isMovie {
            parts.append("Film")
            if let y = d.year { parts.append(y) }
            parts.append("\(d.runtimeMinutes) min")
            return parts.joined(separator: " · ")
        }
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
        return VStack(alignment: .leading, spacing: 16) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(d.genres) { g in
                        NavigationLink(value: Route.genre(g.id, g.name)) { Text(g.name) }.buttonStyle(ChipStyle(selected: false))
                    }
                    ForEach(d.networks ?? []) { n in
                        NavigationLink(value: Route.network(n.id, n.name)) { Text(n.name) }.buttonStyle(ChipStyle(selected: false))
                    }
                }
            }
            VStack(spacing: 0) {
                Rule()
                HStack(spacing: 0) {
                    actionButton(watched ? "eye.fill" : "eye", watched ? "Watched" : "Watch", watched ? Theme.accent : Theme.textMuted, id: "watchedButton") {
                        model.setStatus(watched ? nil : .completed, d.snapshot)
                    }
                    actionButton(rating?.liked == true ? "heart.fill" : "heart", "Like", rating?.liked == true ? Theme.signal : Theme.textMuted, id: "likeDrama") {
                        model.setRating(d.snapshot, rating: rating?.rating, liked: !(rating?.liked ?? false))
                    }
                    actionButton(current == .planToWatch ? "bookmark.fill" : "bookmark", "Watchlist", current == .planToWatch ? Theme.accent : Theme.textMuted, id: "watchlistButton") {
                        model.setStatus(current == .planToWatch ? nil : .planToWatch, d.snapshot)
                    }
                }
                .padding(.vertical, 14)
                Rule()
                VStack(spacing: 8) {
                    Text(rating?.rating == nil ? "Rate" : "Rated").eyebrow()
                    StarPicker(rating10: Binding(get: { model.ratings[d.id]?.rating },
                                                 set: { model.setRating(d.snapshot, rating: $0, liked: model.ratings[d.id]?.liked ?? false) }),
                               starSize: 30)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                Rule()
            }
            HStack(spacing: 10) {
                Button { model.openLog(d.snapshot) } label: { Text("Review or log") }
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
                    Image(systemName: current?.symbol ?? "play.tv").font(.system(size: 17)).foregroundStyle(Theme.text)
                        .frame(width: 48, height: 48)
                        .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(Theme.border, lineWidth: 1))
                }
                .accessibilityLabel(current.map { "Status: \($0.title)" } ?? "Track status")
                .accessibilityIdentifier("statusMenu")
                Menu {
                    Button { model.newList(with: d.snapshot) } label: { Label("New list…", systemImage: "plus") }
                    ForEach(model.lists) { list in
                        Button(list.emoji.map { "\($0) \(list.name)" } ?? list.name) {
                            model.run { try await model.backend.addToList(id: list.id, snapshot: d.snapshot); await model.reloadLists(); model.revision += 1 }
                        }
                    }
                } label: {
                    Image(systemName: "text.badge.plus").font(.system(size: 17)).foregroundStyle(Theme.text)
                        .frame(width: 48, height: 48)
                        .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(Theme.border, lineWidth: 1))
                }
                .accessibilityLabel("Add to list")
            }
        }
        .padding(.horizontal, 16)
    }

    private func actionButton(_ symbol: String, _ title: String, _ color: Color, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: symbol).font(.system(size: 24)).foregroundStyle(color)
                Text(title).font(.system(size: 12, weight: .medium)).foregroundStyle(Theme.textMuted)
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
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text("Next episode").eyebrow().foregroundStyle(Theme.accent)
                Text("Episode \(e.episodeNumber)").font(Theme.display(20, relativeTo: .headline)).foregroundStyle(Theme.text)
                Text(e.airDateValue.map { "Airs \($0.formatted(.dateTime.weekday(.wide).month().day()))" } ?? "Air date TBA")
                    .font(.subheadline).foregroundStyle(Theme.textMuted)
            }
            Spacer()
            if model.status(for: showId) == .watching {
                Text("Alerts on").font(.caption.weight(.semibold)).foregroundStyle(Theme.accent)
            } else {
                Text("Add to Watching for alerts").font(.caption).foregroundStyle(Theme.textMuted).multilineTextAlignment(.trailing).frame(width: 110)
            }
        }
        .padding(.vertical, 12)
        .overlay(alignment: .top) { Rule() }
        .overlay(alignment: .bottom) { Rule() }
        .padding(.horizontal, 16)
    }

    private func overview(_ d: DramaDetail) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionHeader(title: "Story")
            Text(d.overview.isEmpty ? "No synopsis yet." : d.overview)
                .font(Theme.reading(18)).foregroundStyle(Theme.text).lineSpacing(4).lineLimit(expanded ? nil : 4)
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
                                    if let url = ShowImage.url(c.profilePath) {
                                        AsyncImage(url: url) { $0.resizable().scaledToFill() } placeholder: { Theme.surface2 }
                                    } else {
                                        ZStack { Theme.surface2; Text(String(c.name.prefix(1))).font(Theme.display(24)).foregroundStyle(Theme.accent) }
                                    }
                                }
                                .frame(width: 70, height: 70).clipShape(Circle())
                                Text(c.name).font(Theme.reading(13)).foregroundStyle(Theme.text).lineLimit(1)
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
                Text("Episodes").font(Theme.display(22, relativeTo: .title3)).foregroundStyle(Theme.text)
                Spacer()
                if d.realSeasons.count > 1 {
                    Picker("Season", selection: $seasonNumber) {
                        ForEach(d.realSeasons) { s in Text(s.name).tag(s.seasonNumber) }
                    }
                    .tint(Theme.accent)
                }
            }
            if !eps.isEmpty {
                HStack {
                    ProgressView(value: Double(watchedCount), total: Double(max(eps.count, 1))).tint(Theme.accent)
                    Text("\(watchedCount)/\(eps.count)").font(.caption.monospacedDigit()).foregroundStyle(Theme.textDim)
                }
                let aired = eps.filter(\.hasAired)
                if !aired.isEmpty, aired.contains(where: { !model.isWatched($0, showId: d.id) }) {
                    Button("Mark all aired episodes watched") { model.toggleWatched(aired, snapshot: d.snapshot, watched: true) }
                        .font(.subheadline.weight(.semibold)).foregroundStyle(Theme.accent)
                }
            }
            VStack(spacing: 0) {
                ForEach(eps) { e in
                    episodeRow(e, d)
                    Rule()
                }
            }
            .overlay(alignment: .top) { Rule() }
        }
        .padding(.horizontal, 16)
        .task(id: seasonNumber) {
            season = try? await model.catalog.season(showId: d.id, number: seasonNumber)
        }
    }

    private func episodeRow(_ e: Episode, _ d: DramaDetail) -> some View {
        let watched = model.isWatched(e, showId: d.id)
        return HStack(spacing: 12) {
            Text("\(e.episodeNumber)").font(Theme.display(20, relativeTo: .headline)).monospacedDigit().foregroundStyle(Theme.accent).frame(width: 30)
            VStack(alignment: .leading, spacing: 2) {
                Text(e.name).font(Theme.reading(16)).foregroundStyle(Theme.text).lineLimit(1)
                Text(airText(e)).font(.caption).foregroundStyle(e.hasAired ? Theme.textMuted : Theme.accent)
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
                    .font(.title2).foregroundStyle(watched ? Theme.accent : Theme.textMuted)
            }
            .disabled(!e.hasAired && !watched)
            .opacity(!e.hasAired && !watched ? 0.35 : 1)
            .accessibilityLabel(watched ? "Mark episode \(e.episodeNumber) unwatched" : "Mark episode \(e.episodeNumber) watched")
        }
        .padding(.vertical, 10)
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
                                    if e.liked { Image(systemName: "heart.fill").font(.system(size: 9)).foregroundStyle(Theme.signal) }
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
