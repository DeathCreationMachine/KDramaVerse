import SwiftUI

struct LibraryView: View {
    @Environment(AppModel.self) private var model
    @State private var newList = false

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
                    customLists
                }
                .padding(16)
            }
        }
        .screenBackground()
        .navigationTitle("My Lists")
        .sheet(isPresented: $newList) { NewListSheet() }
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

    private var customLists: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "My Collections", action: "New list") { newList = true }
            if model.lists.isEmpty {
                Text("Make your own lists, like “Comfort rewatches” or “Palace dramas”.").font(.subheadline).foregroundStyle(Theme.textDim)
            }
            ForEach(model.lists) { list in
                NavigationLink(value: Route.list(list.id)) {
                    HStack(spacing: 12) {
                        Text(list.emoji ?? "📁").font(.title).frame(width: 48, height: 48).background(Theme.elevated, in: RoundedRectangle(cornerRadius: 12))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(list.name).font(.headline).foregroundStyle(Theme.text)
                            Text("\(list.items.count) drama\(list.items.count == 1 ? "" : "s")").font(.caption).foregroundStyle(Theme.textDim)
                        }
                        Spacer()
                        HStack(spacing: -18) {
                            ForEach(list.items.prefix(3), id: \.showId) { s in
                                PosterView(showId: s.showId, title: s.name, posterPath: s.posterPath, width: 34)
                            }
                        }
                    }
                    .padding(12).card()
                }
                .buttonStyle(.plain)
            }
        }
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
                    SnapshotRow(snapshot: item.snapshot, subtitle: model.myReview(showId: item.showId).map { "Your rating: \($0.rating)/10" })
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

struct CustomListView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let listId: UUID
    @State private var confirmDelete = false

    var body: some View {
        let list = model.lists.first { $0.id == listId }
        List {
            if list?.items.isEmpty ?? true {
                Text("Add dramas from their page with the “+ list” button.").foregroundStyle(Theme.textDim).listRowBackground(Color.clear)
            }
            ForEach(list?.items ?? [], id: \.showId) { s in
                NavigationLink(value: Route.drama(s.showId)) { SnapshotRow(snapshot: s) }
                    .listRowBackground(Color.clear).listRowSeparator(.hidden)
                    .swipeActions {
                        Button(role: .destructive) {
                            model.run { try await model.backend.removeFromList(id: listId, showId: s.showId); model.lists = try await model.backend.customLists() }
                        } label: { Label("Remove", systemImage: "trash") }
                    }
            }
        }
        .listStyle(.plain)
        .screenBackground()
        .navigationTitle("\(list?.emoji ?? "") \(list?.name ?? "List")")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button(role: .destructive) { confirmDelete = true } label: { Image(systemName: "trash") }.accessibilityLabel("Delete list")
            }
        }
        .confirmationDialog("Delete this list?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete List", role: .destructive) {
                model.run { try await model.backend.deleteList(id: listId); model.lists = try await model.backend.customLists(); dismiss() }
            }
        }
    }
}

struct NewListSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var emoji = "💜"
    private let emojis = ["💜", "🌸", "👑", "☔️", "🔥", "😭", "🍜", "🌙", "🎤", "🕵️", "💌", "⭐️"]

    var body: some View {
        NavigationStack {
            Form {
                Section("Name") { TextField("e.g. Comfort rewatches", text: $name) }.listRowBackground(Theme.card)
                Section("Icon") {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 6), spacing: 10) {
                        ForEach(emojis, id: \.self) { e in
                            Text(e).font(.title2).frame(width: 44, height: 44)
                                .background(emoji == e ? Theme.rose.opacity(0.35) : Theme.elevated, in: RoundedRectangle(cornerRadius: 10))
                                .onTapGesture { emoji = e }
                        }
                    }
                }
                .listRowBackground(Theme.card)
            }
            .screenBackground()
            .navigationTitle("New List")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Create") {
                        model.run {
                            _ = try await model.backend.createList(name: name, emoji: emoji)
                            model.lists = try await model.backend.customLists()
                            dismiss()
                        }
                    }
                    .bold().disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
        .presentationDetents([.medium])
    }
}
