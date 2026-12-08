import SwiftUI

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
