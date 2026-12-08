import SwiftUI

struct LibraryView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ScrollView {
            if !model.signedIn {
                VStack(spacing: 16) {
                    EmptyState(symbol: "rectangle.stack.badge.person.crop", title: "Your drama shelf",
                               message: "Sign in to track what you're watching, plan your next binge and log every episode.")
                    Button("Sign In") { model.showAuth = true }.buttonStyle(PrimaryButtonStyle()).padding(.horizontal, 40)
                }
                .padding(.top, 60)
            } else {
                VStack(alignment: .leading, spacing: 22) {
                    summary
                    watchingSection
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                        ForEach(WatchStatus.allCases.filter { $0 != .watching }) { s in
                            NavigationLink(value: Route.status(s)) { statusTile(s) }.buttonStyle(.plain)
                        }
                        NavigationLink(value: Route.status(.watching)) { statusTile(.watching) }.buttonStyle(.plain)
                    }
                }
                .padding(16)
            }
        }
        .screenBackground()
        .navigationTitle("Watching & Tracker")
        .refreshable { await model.reloadUserData() }
        .accessibilityIdentifier("libraryScreen")
    }

    private var summary: some View {
        let s = model.stats
        return HStack(spacing: 0) {
            stat("\(s.episodesWatched)", "episodes")
            Divider().frame(height: 34).overlay(Theme.stroke)
            stat(String(format: "%.0f", s.hoursWatched), "hours")
            Divider().frame(height: 34).overlay(Theme.stroke)
            stat("\(s.completed)", "completed")
        }
        .padding(.vertical, 14).card()
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(spacing: 2) {
            Text(value).font(Theme.title(24)).foregroundStyle(Theme.text)
            Text(label).font(.caption).foregroundStyle(Theme.textDim)
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder private var watchingSection: some View {
        let watching = model.library.filter { $0.status == .watching }
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "Continue Watching")
            if watching.isEmpty {
                Text("Nothing here yet. Add a drama to Watching from its page.").font(.subheadline).foregroundStyle(Theme.textDim)
            }
            ForEach(watching) { item in
                NavigationLink(value: Route.drama(item.showId)) { ProgressRow(item: item) }.buttonStyle(.plain)
            }
        }
    }

    private func statusTile(_ s: WatchStatus) -> some View {
        let count = model.library.filter { $0.status == s }.count
        return HStack {
            Image(systemName: s.symbol).font(.title3).foregroundStyle(Theme.roseSoft)
            VStack(alignment: .leading, spacing: 0) {
                Text(s.title).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text).lineLimit(1)
                Text("\(count) drama\(count == 1 ? "" : "s")").font(.caption).foregroundStyle(Theme.textDim)
            }
            Spacer(minLength: 0)
        }
        .padding(14).card()
    }

}

struct ProgressRow: View {
    @Environment(AppModel.self) private var model
    let item: LibraryItem

    var body: some View {
        let watched = model.watched(showId: item.showId).count
        let total = max(item.snapshot.totalEpisodes, 1)
        HStack(spacing: 14) {
            PosterView(showId: item.showId, title: item.snapshot.name, posterPath: item.snapshot.posterPath, width: 58)
            VStack(alignment: .leading, spacing: 6) {
                Text(item.snapshot.name).font(.headline).foregroundStyle(Theme.text).lineLimit(1)
                Text(watched >= total ? "All caught up" : "Next: Episode \(watched + 1)").font(.subheadline).foregroundStyle(Theme.roseSoft)
                ProgressView(value: Double(min(watched, total)), total: Double(total)).tint(Theme.rose)
                Text("\(watched) of \(item.snapshot.totalEpisodes) episodes").font(.caption).foregroundStyle(Theme.textDim)
            }
        }
        .padding(12).card()
    }
}

struct SnapshotRow: View {
    let snapshot: DramaSnapshot
    var subtitle: String?
    var body: some View {
        HStack(spacing: 14) {
            PosterView(showId: snapshot.showId, title: snapshot.name, posterPath: snapshot.posterPath, width: 52)
            VStack(alignment: .leading, spacing: 3) {
                Text(snapshot.name).font(.headline).foregroundStyle(Theme.text).lineLimit(1)
                Text(subtitle ?? ([snapshot.year].compactMap { $0 } + snapshot.genres.prefix(2)).joined(separator: " · "))
                    .font(.caption).foregroundStyle(Theme.textDim).lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(10).card(14)
    }
}

struct StatusListView: View {
    @Environment(AppModel.self) private var model
    let status: WatchStatus
    var body: some View {
        let items = model.library.filter { $0.status == status }
        List {
            if items.isEmpty { Text("No dramas here yet.").foregroundStyle(Theme.textDim).listRowBackground(Color.clear) }
            ForEach(items) { item in
                NavigationLink(value: Route.drama(item.showId)) {
                    SnapshotRow(snapshot: item.snapshot, subtitle: model.diary.first { $0.showId == item.showId && $0.rating != nil }.map { "Your rating: \(Stars.text($0.rating))" })
                }
                .listRowBackground(Color.clear).listRowSeparator(.hidden)
                .swipeActions {
                    Button(role: .destructive) { model.setStatus(nil, item.snapshot) } label: { Label("Remove", systemImage: "trash") }
                }
            }
        }
        .listStyle(.plain)
        .screenBackground()
        .navigationTitle(status.title)
    }
}

