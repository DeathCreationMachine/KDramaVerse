import SwiftUI

/// A list: ranked or unranked entries with notes, likes, comments and sharing.
struct ListDetailView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let listId: UUID
    @State private var list: CustomList?
    @State private var loaded = false
    @State private var reporting = false
    @State private var confirmDelete = false

    var body: some View {
        ScrollView {
            if let l = list {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 8) {
                        if let o = l.owner {
                            NavigationLink(value: Route.user(o.id)) {
                                HStack(spacing: 8) {
                                    AvatarView(profile: o, size: 26)
                                    Text("List by").font(.subheadline).foregroundStyle(Theme.textDim)
                                    UserNameLabel(profile: o)
                                }
                            }
                            .buttonStyle(.plain)
                        }
                        Text("\(l.emoji.map { "\($0) " } ?? "")\(l.name)").font(Theme.title(28)).foregroundStyle(Theme.text)
                        HStack(spacing: 10) {
                            if l.ranked { Label("Ranked", systemImage: "list.number") }
                            if !l.isPublic { Label("Private", systemImage: "lock.fill") }
                            Text("\(l.entries.count) drama\(l.entries.count == 1 ? "" : "s")")
                        }
                        .font(.caption.weight(.semibold)).foregroundStyle(Theme.textDim)
                        if !l.description.isEmpty { Text(l.description).font(.body).foregroundStyle(Theme.text.opacity(0.9)) }
                    }
                    ForEach(Array(l.sortedEntries.enumerated()), id: \.element.id) { i, e in
                        NavigationLink(value: Route.drama(e.snapshot.showId)) {
                            HStack(alignment: .top, spacing: 12) {
                                if l.ranked {
                                    Text("\(i + 1)").font(Theme.title(24)).foregroundStyle(Theme.roseSoft).frame(width: 34)
                                }
                                PosterView(showId: e.snapshot.showId, title: e.snapshot.name, posterPath: e.snapshot.posterPath, width: 56)
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(e.snapshot.name).font(.headline).foregroundStyle(Theme.text)
                                    if let y = e.snapshot.year { Text(y).font(.caption).foregroundStyle(Theme.textDim) }
                                    if !e.note.isEmpty { Text(e.note).font(.subheadline).foregroundStyle(Theme.text.opacity(0.85)).multilineTextAlignment(.leading) }
                                }
                                Spacer(minLength: 0)
                            }
                            .padding(.vertical, 10).overlay(alignment: .bottom) { Rule() }
                        }
                        .buttonStyle(.plain)
                    }
                    if l.entries.isEmpty { EmptyState(symbol: "rectangle.stack.badge.plus", title: "Empty list", message: "Add dramas from any drama page.") }
                    HStack(spacing: 18) {
                        LikeButton(liked: l.likedByMe, count: l.likeCount) { liked in
                            guard model.requireSignIn(), l.ownerId != model.userID else { return }
                            list?.likedByMe = liked; list?.likeCount += liked ? 1 : -1
                            model.run { try await model.backend.setLike(target: .list, id: l.id, liked: liked) }
                        }
                        .disabled(l.ownerId == model.userID)
                        Spacer()
                    }
                    Divider().overlay(Theme.stroke)
                    if l.isPublic {
                        CommentsSection(target: .list, targetId: l.id, ownerId: l.ownerId) { n in list?.commentCount = n }
                    }
                }
                .padding(16)
            } else if loaded {
                EmptyState(symbol: "list.bullet.rectangle", title: "List unavailable", message: "It may be private or deleted.").padding(.top, 80)
            } else { ProgressView().frame(maxWidth: .infinity).padding(80) }
        }
        .screenBackground()
        .navigationTitle("List")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if let l = list {
                ToolbarItem(placement: .primaryAction) { ShareCardButton(content: .list(l), title: l.name) }
                ToolbarItem(placement: .primaryAction) {
                    if l.ownerId == model.userID {
                        Menu {
                            Button { model.editList(l) } label: { Label("Edit List", systemImage: "pencil") }
                            Button(role: .destructive) { confirmDelete = true } label: { Label("Delete List", systemImage: "trash") }
                        } label: { Image(systemName: "ellipsis.circle") }
                        .accessibilityIdentifier("listOwnerMenu")
                    } else {
                        ContentMenu(target: .list, id: l.id, authorId: l.ownerId, onChange: { dismiss() }, reporting: $reporting)
                    }
                }
            }
        }
        .confirmationDialog("Delete this list?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                model.run {
                    try await model.backend.deleteList(id: listId)
                    await model.reloadLists()
                    model.revision += 1
                    dismiss()
                }
            }
        }
        .sheet(isPresented: $reporting) { ReportSheet(target: .list, id: listId) }
        .task(id: model.revision) { list = try? await model.backend.list(id: listId); loaded = true }
        .accessibilityIdentifier("listScreen")
    }
}

/// Create or edit a list: name, description, ranked/public toggles, add, reorder and annotate entries.
struct ListEditorSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State var draft: ListDraft
    @State private var adding = false
    @State private var error: String?
    @State private var saving = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    TextField("List name", text: $draft.name).font(.headline).accessibilityIdentifier("listName")
                    TextField("Description (optional)", text: $draft.description, axis: .vertical).lineLimit(2...6)
                    Toggle("Ranked list", isOn: $draft.ranked).tint(Theme.rose)
                    Toggle("Public", isOn: $draft.isPublic).tint(Theme.rose)
                } footer: {
                    Text(draft.isPublic ? "Anyone can see, like and comment on public lists." : "Only you can see this list.")
                }
                .listRowBackground(Theme.card)

                Section {
                    ForEach($draft.entries) { $e in
                        HStack(alignment: .top, spacing: 10) {
                            if draft.ranked, let i = draft.entries.firstIndex(where: { $0.id == e.id }) {
                                Text("\(i + 1)").font(.headline.monospacedDigit()).foregroundStyle(Theme.roseSoft).frame(width: 24)
                            }
                            PosterView(showId: e.snapshot.showId, title: e.snapshot.name, posterPath: e.snapshot.posterPath, width: 36)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(e.snapshot.name).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text)
                                TextField("Add a note", text: $e.note, axis: .vertical).font(.caption).lineLimit(1...3)
                            }
                        }
                    }
                    .onMove { draft.entries.move(fromOffsets: $0, toOffset: $1) }
                    .onDelete { draft.entries.remove(atOffsets: $0) }
                    Button { adding = true } label: { Label("Add a drama", systemImage: "plus.circle.fill") }.foregroundStyle(Theme.roseSoft)
                } header: {
                    Text("\(draft.entries.count) drama\(draft.entries.count == 1 ? "" : "s")")
                } footer: {
                    Text("Drag to reorder. Swipe to remove.")
                }
                .listRowBackground(Theme.card)

                if let error { Section { ErrorBanner(message: error) }.listRowBackground(Color.clear) }
            }
            .environment(\.editMode, .constant(.active))
            .scrollContentBackground(.hidden)
            .screenBackground()
            .navigationTitle(draft.id == nil ? "New List" : "Edit List")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { Task { await save() } }.bold()
                        .disabled(draft.name.trimmingCharacters(in: .whitespaces).isEmpty || saving)
                        .accessibilityIdentifier("saveList")
                }
            }
            .sheet(isPresented: $adding) {
                DramaPickerSheet { snapshot in
                    if !draft.entries.contains(where: { $0.snapshot.showId == snapshot.showId }) {
                        draft.entries.append(ListEntry(snapshot: snapshot, position: draft.entries.count + 1, note: ""))
                    }
                }
            }
        }
    }

    private func save() async {
        error = nil
        saving = true; defer { saving = false }
        do {
            let saved = try await model.backend.saveList(draft)
            await model.reloadLists()
            model.revision += 1
            dismiss()
            if draft.id == nil { model.push(.list(saved.id)) }
        } catch { self.error = error.localizedDescription }
    }
}

/// Search the catalog and return a snapshot (used by the list editor and Top 4 picker).
struct DramaPickerSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    var onPick: (DramaSnapshot) -> Void
    @State private var query = ""
    @State private var results: [Drama] = []

    var body: some View {
        NavigationStack {
            List {
                ForEach(results) { d in
                    Button {
                        Task {
                            if let detail = try? await model.catalog.detail(id: d.id) { onPick(detail.snapshot) }
                            dismiss()
                        }
                    } label: {
                        HStack(spacing: 12) {
                            PosterView(showId: d.id, title: d.name, posterPath: d.posterPath, width: 36)
                            Text(d.name).foregroundStyle(Theme.text)
                            Spacer()
                            if let y = d.year { Text(y).font(.caption).foregroundStyle(Theme.textDim) }
                        }
                    }
                    .listRowBackground(Theme.card)
                }
            }
            .scrollContentBackground(.hidden)
            .screenBackground()
            .navigationTitle("Add a Drama")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search K-dramas")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
            .task(id: query) {
                if query.isEmpty { results = (try? await model.catalog.section(.trending)) ?? []; return }
                try? await Task.sleep(for: .milliseconds(250))
                guard !Task.isCancelled else { return }
                results = (try? await model.catalog.search(query)) ?? []
            }
        }
    }
}
