import SwiftUI

/// Diary & Lists tab with segmented journal layout:
/// Diary (date-column entries), Lists (personal + community lists), and Watchlist.
struct DiaryListsHubView: View {
    @Environment(AppModel.self) private var model
    @State private var tab = 0
    @State private var popularLists: [CustomList] = []

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Space.m) {
                Picker("Section", selection: $tab) {
                    Text("Diary").tag(0)
                    Text("Lists").tag(1)
                    Text("Watchlist").tag(2)
                }
                .pickerStyle(.segmented)

                if tab == 0 {
                    diaryTab
                } else if tab == 1 {
                    listsTab
                } else {
                    watchlistTab
                }
                BannerSlot().frame(maxWidth: .infinity)
            }
            .padding(.horizontal, Theme.Space.m)
            .padding(.bottom, Theme.Space.xl)
        }
        .screenBackground()
        .navigationTitle("Diary & Lists")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    if tab == 1 { model.newList() }
                    else if model.requireSignIn() { model.showLogPicker = true }
                } label: {
                    Image(systemName: "plus")
                }
                .accessibilityLabel(tab == 1 ? "New list" : "Log a drama")
            }
        }
        .task(id: model.revision) {
            popularLists = (try? await model.backend.popularLists(showId: nil)) ?? []
        }
        .accessibilityIdentifier("diaryScreen")
    }

    private var diaryTab: some View {
        VStack(alignment: .leading, spacing: 0) {
            if !model.signedIn {
                EmptyState(symbol: "book.closed", title: "Your drama diary",
                           message: "Sign in to log episodes, write reviews, and keep your watch history synced.")
                Button("Sign In") { model.showAuth = true }
                    .buttonStyle(PrimaryButtonStyle())
                    .padding(.horizontal, Theme.Space.l)
            } else if model.diary.isEmpty {
                EmptyState(symbol: "book.closed", title: "Your diary is empty",
                           message: "Tap + on Home, or Log on any drama page, and your first entry lands here.")
            } else {
                ForEach(model.diary.sorted { $0.watchedOn > $1.watchedOn }) { log in
                    NavigationLink(value: Route.review(log.id)) {
                        HStack(alignment: .top, spacing: Theme.Space.m) {
                            VStack(spacing: 0) {
                                Text(log.watchedOn.formatted(.dateTime.day()))
                                    .font(Theme.tabular(20, weight: .bold))
                                    .foregroundStyle(Theme.ink)
                                Text(log.watchedOn.formatted(.dateTime.month(.abbreviated)))
                                    .font(Theme.caption)
                                    .foregroundStyle(Theme.inkSoft)
                            }
                            .frame(width: 40)

                            PosterView(showId: log.showId, title: log.showName, posterPath: log.posterPath, width: 44, showTitleOnFallback: false)

                            VStack(alignment: .leading, spacing: 3) {
                                Text(log.showName)
                                    .font(Theme.headline(15))
                                    .foregroundStyle(Theme.ink)
                                    .lineLimit(1)
                                HStack(spacing: Theme.Space.s) {
                                    StarsView(rating10: log.rating, size: 11)
                                    if log.rewatch {
                                        Label("Rewatch", systemImage: "arrow.counterclockwise")
                                            .font(Theme.caption)
                                            .foregroundStyle(Theme.sage)
                                    }
                                }
                                if log.hasReview {
                                    Text(log.review)
                                        .font(Theme.small)
                                        .foregroundStyle(Theme.inkSoft)
                                        .lineLimit(3)
                                }
                                if !log.tags.isEmpty {
                                    Text(log.tags.map { "#\($0)" }.joined(separator: "  "))
                                        .font(Theme.caption)
                                        .foregroundStyle(Theme.sage)
                                }
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(.vertical, Theme.Space.m)
                    }
                    .buttonStyle(.plain)
                    Hairline()
                }
            }
        }
    }

    private var listsTab: some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            Button("New list") { model.newList() }
                .buttonStyle(PrimaryButtonStyle())

            if !model.lists.isEmpty {
                SectionHeader(title: "Your lists")
                ForEach(model.lists) { list in
                    ListCard(list: list)
                }
            }
            if !popularLists.isEmpty {
                SectionHeader(title: "Community lists")
                ForEach(popularLists) { list in
                    ListCard(list: list)
                }
            }
        }
    }

    private var watchlistTab: some View {
        let planned = model.library.filter { $0.status == .planToWatch }
        let watching = model.library.filter { $0.status == .watching }
        return VStack(alignment: .leading, spacing: Theme.Space.m) {
            if !watching.isEmpty {
                SectionHeader(title: "Watching now", action: "All shelves") {
                    model.push(.tracking)
                }
                ForEach(watching) { item in
                    NavigationLink(value: Route.drama(item.showId)) {
                        libraryRow(item)
                    }
                    .buttonStyle(.plain)
                    Hairline()
                }
            }
            SectionHeader(title: "Watchlist (\(planned.count))", action: watching.isEmpty ? "All shelves" : nil) {
                model.push(.tracking)
            }
            if planned.isEmpty {
                EmptyState(symbol: "clock", title: "Watchlist is empty",
                           message: "Tap Watchlist on any drama to save it for later.")
            } else {
                ForEach(planned) { item in
                    NavigationLink(value: Route.drama(item.showId)) {
                        libraryRow(item)
                    }
                    .buttonStyle(.plain)
                    Hairline()
                }
            }
        }
    }

    private func libraryRow(_ item: LibraryItem) -> some View {
        HStack(spacing: Theme.Space.m) {
            PosterView(showId: item.showId, title: item.snapshot.name, posterPath: item.snapshot.posterPath, width: 44, showTitleOnFallback: false)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.snapshot.name).font(Theme.headline(15)).foregroundStyle(Theme.ink).lineLimit(1)
                Text(item.status.title).font(Theme.caption).foregroundStyle(Theme.inkSoft)
            }
            Spacer()
            Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.inkSoft)
        }
        .padding(.vertical, Theme.Space.s)
    }
}

/// Diary: every log, newest first, grouped by month.
struct DiaryView: View {
    @Environment(AppModel.self) private var model
    let userId: UUID
    @State private var entries: [LogEntry]?

    var body: some View {
        List {
            if let entries {
                if entries.isEmpty {
                    EmptyState(symbol: "book.closed", title: "No diary entries", message: "Tap + to log the first drama or episode.")
                        .listRowBackground(Color.clear)
                }
                ForEach(StatsEngine.groupedByMonth(entries)) { group in
                    Section {
                        ForEach(group.entries) { e in
                            NavigationLink(value: Route.review(e.id)) { DiaryRow(entry: e) }
                                .listRowBackground(Theme.card.opacity(0.6))
                                .swipeActions {
                                    if e.userId == model.userID {
                                        Button(role: .destructive) {
                                            model.run {
                                                try await model.backend.deleteLog(id: e.id)
                                                model.diary = try await model.backend.diary(userId: nil)
                                                model.revision += 1
                                            }
                                        } label: { Label("Delete", systemImage: "trash") }
                                        Button { model.openLog(e.snapshot, existing: e) } label: { Label("Edit", systemImage: "pencil") }.tint(Theme.lavender)
                                    }
                                }
                        }
                    } header: {
                        Text(group.key.uppercased()).font(.caption.weight(.heavy)).kerning(1).foregroundStyle(Theme.roseSoft)
                    }
                }
            } else {
                ProgressView().frame(maxWidth: .infinity).listRowBackground(Color.clear)
            }
        }
        .scrollContentBackground(.hidden)
        .screenBackground()
        .navigationTitle("Diary")
        .task(id: model.revision) { entries = (try? await model.backend.diary(userId: userId)) ?? [] }
        .refreshable { entries = (try? await model.backend.diary(userId: userId)) ?? [] }
        .accessibilityIdentifier("diaryScreen")
    }
}

struct DiaryRow: View {
    let entry: LogEntry
    var body: some View {
        HStack(spacing: 12) {
            VStack(spacing: 0) {
                Text(entry.watchedOn.formatted(.dateTime.day())).font(Theme.title(22)).foregroundStyle(Theme.text)
                Text(entry.watchedOn.formatted(.dateTime.weekday(.abbreviated))).font(.caption2).foregroundStyle(Theme.textDim)
            }
            .frame(width: 38)
            PosterView(showId: entry.showId, title: entry.showName, posterPath: entry.posterPath, width: 36)
            VStack(alignment: .leading, spacing: 3) {
                Text(entry.showName).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text).lineLimit(1)
                HStack(spacing: 6) {
                    if let s = entry.scopeLabel { Text(s).font(.caption2.weight(.bold)).foregroundStyle(Theme.roseSoft) }
                    StarsView(rating10: entry.rating, size: 10)
                }
            }
            Spacer(minLength: 0)
            HStack(spacing: 6) {
                if entry.liked { Image(systemName: "heart.fill").foregroundStyle(Theme.rose).accessibilityLabel("Liked") }
                if entry.rewatch { Image(systemName: "arrow.triangle.2.circlepath").foregroundStyle(Theme.lavender).accessibilityLabel("Rewatch") }
                if entry.hasReview { Image(systemName: "text.alignleft").foregroundStyle(Theme.textDim).accessibilityLabel("Has review") }
            }
            .font(.caption)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Activity: what people I follow did, what I did, and what happened to my stuff.
struct ActivityView: View {
    @Environment(AppModel.self) private var model
    @State private var scope: ActivityScope = .friends
    @State private var items: [ActivityItem]?

    var body: some View {
        VStack(spacing: 0) {
            SegmentBar(items: ActivityScope.allCases, selection: $scope) { $0.title }.padding(.vertical, 8)
            ScrollView {
                LazyVStack(spacing: 10) {
                    if !model.signedIn {
                        EmptyState(symbol: "bolt.heart", title: "See what friends are watching", message: "Sign in and follow members to fill your feed.")
                        Button("Sign In") { model.showAuth = true }.buttonStyle(PrimaryButtonStyle()).padding(.horizontal, 40)
                    } else if let items {
                        if items.isEmpty { empty }
                        ForEach(items) { item in
                            let row = ActivityRow(item: item)
                            if let route = row.route {
                                NavigationLink(value: route) { row }.buttonStyle(.plain)
                            } else { row }
                        }
                    } else { ProgressView().padding(40) }
                }
                .padding(16)
            }
        }
        .screenBackground()
        .navigationTitle("Activity")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: "\(scope.rawValue)-\(model.revision)-\(model.signedIn)") { await load() }
        .refreshable { await load() }
        .accessibilityIdentifier("activityScreen")
    }

    @ViewBuilder private var empty: some View {
        switch scope {
        case .friends: EmptyState(symbol: "person.2", title: "Your feed is quiet", message: "Follow members from Search or any review to see their diary here.")
        case .you: EmptyState(symbol: "book", title: "Nothing yet", message: "Log, review, like and make lists. It all shows up here.")
        case .incoming: EmptyState(symbol: "bell", title: "No notifications", message: "Likes, comments and new followers will appear here.")
        }
    }

    private func load() async {
        guard model.signedIn else { items = []; return }
        items = (try? await model.backend.activity(scope)) ?? []
    }
}

/// Followers / following.
struct MemberListView: View {
    @Environment(AppModel.self) private var model
    let userId: UUID
    let followers: Bool
    @State private var people: [PublicProfile]?
    var body: some View {
        ScrollView {
            LazyVStack(spacing: 10) {
                if let people {
                    if people.isEmpty { EmptyState(symbol: "person.2", title: followers ? "No followers yet" : "Not following anyone", message: "") }
                    ForEach(people) { MemberRow(profile: $0) }
                } else { ProgressView().padding(40) }
            }
            .padding(16)
        }
        .screenBackground()
        .navigationTitle(followers ? "Followers" : "Following")
        .task {
            if followers { people = (try? await model.backend.followers(userId: userId)) ?? [] }
            else { people = (try? await model.backend.following(userId: userId)) ?? [] }
        }
    }
}
