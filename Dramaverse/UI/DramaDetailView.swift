import SwiftUI

struct DramaDetailView: View {
    @Environment(AppModel.self) private var model
    let showId: Int
    @State private var detail: DramaDetail?
    @State private var season: SeasonDetail?
    @State private var seasonNumber = 1
    @State private var reviews: [Review] = []
    @State private var threads: [ForumThread] = []
    @State private var error: String?
    @State private var showReview = false
    @State private var expanded = false

    var body: some View {
        ScrollView {
            if let d = detail {
                VStack(alignment: .leading, spacing: 22) {
                    header(d)
                    actions(d)
                    if let next = d.nextEpisodeToAir { nextEpisode(next) }
                    overview(d)
                    cast(d)
                    episodes(d)
                    reviewSection(d)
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
        .sheet(isPresented: $showReview) {
            if let d = detail { ReviewComposer(detail: d) { Task { await loadReviews() } } }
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
        return VStack(alignment: .leading, spacing: 12) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) { ForEach(d.genres) { g in Text(g.name).font(.caption.weight(.semibold)).foregroundStyle(Theme.textDim).padding(.horizontal, 10).padding(.vertical, 5).background(Theme.card, in: Capsule()) } }
            }
            HStack(spacing: 10) {
                Menu {
                    ForEach(WatchStatus.allCases) { s in
                        Button { model.setStatus(s, d.snapshot) } label: { Label(s.title, systemImage: current == s ? "checkmark" : s.symbol) }
                    }
                    if current != nil {
                        Divider()
                        Button(role: .destructive) { model.setStatus(nil, d.snapshot) } label: { Label("Remove from My Lists", systemImage: "trash") }
                    }
                } label: {
                    Label(current?.title ?? "Add to List", systemImage: current?.symbol ?? "plus")
                        .font(.headline).foregroundStyle(.white)
                        .frame(maxWidth: .infinity).padding(.vertical, 12)
                        .background(current == nil ? AnyShapeStyle(Theme.roseGradient) : AnyShapeStyle(Theme.elevated), in: Capsule())
                }
                .accessibilityIdentifier("statusMenu")

                Button { if model.requireSignIn() { showReview = true } } label: {
                    Label(model.myReview(showId: d.id).map { "\($0.rating)/10" } ?? "Rate", systemImage: "star.fill")
                        .font(.headline).foregroundStyle(Theme.gold)
                        .padding(.vertical, 12).padding(.horizontal, 18)
                        .background(Theme.elevated, in: Capsule())
                }
                Menu {
                    if model.lists.isEmpty { Text("Create a list in My Lists first") }
                    ForEach(model.lists) { list in
                        Button("\(list.emoji ?? "📁") \(list.name)") {
                            model.run { try await model.backend.addToList(id: list.id, snapshot: d.snapshot); model.lists = try await model.backend.customLists() }
                        }
                    }
                } label: {
                    Image(systemName: "text.badge.plus").font(.headline).foregroundStyle(Theme.text)
                        .frame(width: 46, height: 46).background(Theme.elevated, in: Circle())
                }
                .accessibilityLabel("Add to custom list")
            }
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
            SectionHeader(title: "Reviews", action: model.myReview(showId: d.id) == nil ? "Write one" : "Edit yours") {
                if model.requireSignIn() { showReview = true }
            }
            if reviews.isEmpty {
                Text("No reviews yet. Be the first!").font(.subheadline).foregroundStyle(Theme.textDim)
            } else {
                let avg = Double(reviews.reduce(0) { $0 + $1.rating }) / Double(reviews.count)
                RatingBadge(value: avg, label: "KDramaVerse · \(reviews.count) review\(reviews.count == 1 ? "" : "s")")
                ForEach(reviews.prefix(5)) { r in ReviewCard(review: r) { Task { await loadReviews() } } }
            }
        }
        .padding(.horizontal, 16)
    }

    private func discussionSection(_ d: DramaDetail) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "Discussion", action: "See all") {
                appendRoute(.showThreads(showId: d.id, showName: d.name))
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

    private func appendRoute(_ r: Route) {
        switch model.tab {
        case .discover: model.discoverPath.append(r)
        case .library: model.libraryPath.append(r)
        case .community: model.communityPath.append(r)
        case .profile: model.profilePath.append(r)
        }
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
        await loadReviews()
        threads = (try? await model.backend.threads(boardId: nil, showId: showId)) ?? []
    }

    private func loadReviews() async {
        reviews = (try? await model.backend.reviews(showId: showId)) ?? []
        if model.signedIn { model.myReviews = (try? await model.backend.myReviews()) ?? model.myReviews }
    }
}

struct ReviewCard: View {
    @Environment(AppModel.self) private var model
    let review: Review
    var onChange: () -> Void = {}
    @State private var revealSpoilers = false
    @State private var reporting = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                AvatarView(profile: review.author, size: 32)
                VStack(alignment: .leading, spacing: 1) {
                    UserNameLabel(profile: review.author)
                    Text(review.createdAt.relative).font(.caption2).foregroundStyle(Theme.textDim)
                }
                Spacer()
                Text("\(review.rating)/10").font(.headline.monospacedDigit()).foregroundStyle(Theme.gold)
                ContentMenu(target: .review, id: review.id, authorId: review.userId, onChange: onChange, reporting: $reporting)
            }
            if !review.body.isEmpty {
                if review.containsSpoilers && !revealSpoilers {
                    Button { revealSpoilers = true } label: {
                        Label("Contains spoilers · tap to reveal", systemImage: "eye.slash").font(.subheadline).foregroundStyle(Theme.roseSoft)
                    }
                } else {
                    Text(review.body).font(.subheadline).foregroundStyle(Theme.text.opacity(0.92))
                }
            }
        }
        .padding(14).card()
        .sheet(isPresented: $reporting) { ReportSheet(target: .review, id: review.id) }
    }
}

struct ReviewComposer: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let detail: DramaDetail
    var onSaved: () -> Void
    @State private var rating = 8
    @State private var text = ""
    @State private var spoilers = false
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Form {
                Section("Your rating") {
                    VStack(spacing: 12) {
                        Text("\(rating)").font(.system(size: 54, weight: .bold, design: .serif)).foregroundStyle(Theme.gold)
                        HStack(spacing: 4) {
                            ForEach(1...10, id: \.self) { i in
                                Image(systemName: i <= rating ? "star.fill" : "star")
                                    .foregroundStyle(i <= rating ? Theme.gold : Theme.textDim)
                                    .font(.title3)
                                    .onTapGesture { rating = i }
                                    .accessibilityLabel("\(i) of 10")
                            }
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
                .listRowBackground(Theme.card)
                Section("Review (optional)") {
                    TextField("What did you think?", text: $text, axis: .vertical).lineLimit(4...10)
                    Toggle("Contains spoilers", isOn: $spoilers)
                }
                .listRowBackground(Theme.card)
                if let error { Section { ErrorBanner(message: error) }.listRowBackground(Color.clear) }
                if model.myReview(showId: detail.id) != nil {
                    Section {
                        Button("Delete my review", role: .destructive) {
                            Task {
                                try? await model.backend.deleteReview(showId: detail.id)
                                model.myReviews = (try? await model.backend.myReviews()) ?? []
                                onSaved(); dismiss()
                            }
                        }
                    }
                    .listRowBackground(Theme.card)
                }
            }
            .screenBackground()
            .navigationTitle(detail.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        Task {
                            do {
                                try await model.backend.saveReview(showId: detail.id, showName: detail.name, rating: rating, body: text, spoilers: spoilers)
                                model.myReviews = (try? await model.backend.myReviews()) ?? []
                                onSaved(); dismiss()
                            } catch { self.error = error.localizedDescription }
                        }
                    }
                    .bold()
                }
            }
            .onAppear {
                if let r = model.myReview(showId: detail.id) { rating = r.rating; text = r.body; spoilers = r.containsSpoilers }
            }
        }
    }
}
