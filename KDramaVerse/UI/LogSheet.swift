import SwiftUI

/// The diary entry composer: date watched, half-star rating, heart, rewatch, review, spoilers, tags; whole series or one episode.
struct LogSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let request: LogRequest

    @State private var scopeEpisode = false
    @State private var season = 1
    @State private var episode = 1
    @State private var watchedOn = Date()
    @State private var rating: Int?
    @State private var liked = false
    @State private var rewatch = false
    @State private var review = ""
    @State private var spoilers = false
    @State private var tagsText = ""
    @State private var error: String?
    @State private var saving = false
    @State private var showTerms = false
    @State private var confirmDelete = false

    private var isEditing: Bool { request.existing != nil && model.diary.contains { $0.id == request.existing?.id } }
    private var totalEpisodes: Int { max(request.snapshot.totalEpisodes, episode, 1) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 14) {
                        PosterView(showId: request.snapshot.showId, title: request.snapshot.name, posterPath: request.snapshot.posterPath, width: 64)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(request.snapshot.name).font(Theme.title(20)).foregroundStyle(Theme.text)
                            if let y = request.snapshot.year { Text(y).font(.caption).foregroundStyle(Theme.textDim) }
                            if !request.snapshot.isMovie {
                                Picker("Log", selection: $scopeEpisode) {
                                    Text("Whole series").tag(false)
                                    Text("Episode").tag(true)
                                }
                                .pickerStyle(.segmented)
                                .accessibilityIdentifier("logScope")
                            } else {
                                Text("Korean Film · \(request.snapshot.runtimeMinutes) min")
                                    .font(.caption)
                                    .foregroundStyle(Theme.textDim)
                            }
                        }
                    }
                    if scopeEpisode && !request.snapshot.isMovie {
                        Stepper("Season \(season)", value: $season, in: 1...30)
                        Stepper("Episode \(episode)", value: $episode, in: 1...max(totalEpisodes, 200))
                    }
                }
                .listRowBackground(Theme.card)

                Section {
                    DatePicker("Watched on", selection: $watchedOn, in: ...Date(), displayedComponents: .date)
                        .tint(Theme.rose)
                    VStack(spacing: 10) {
                        HStack {
                            Text("Rating").foregroundStyle(Theme.textDim)
                            Spacer()
                            Text(rating.map { Stars.label($0) } ?? "Tap or drag").font(.caption).foregroundStyle(Theme.textDim)
                        }
                        HStack {
                            StarPicker(rating10: $rating, starSize: 32)
                            Spacer()
                            HeartToggle(liked: $liked, size: 30)
                        }
                    }
                    .padding(.vertical, 4)
                    Toggle(isOn: $rewatch) { Label("I've watched this before", systemImage: "arrow.triangle.2.circlepath") }
                        .tint(Theme.rose)
                }
                .listRowBackground(Theme.card)

                Section("Review") {
                    TextField("Add a review…", text: $review, axis: .vertical)
                        .lineLimit(4...12)
                        .accessibilityIdentifier("reviewField")
                    Toggle("Contains spoilers", isOn: $spoilers).tint(Theme.rose)
                }
                .listRowBackground(Theme.card)

                Section {
                    TextField("Tags, separated by commas", text: $tagsText)
                        .textInputAutocapitalization(.never)
                    if !tags.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 6) {
                                ForEach(tags, id: \.self) { t in
                                    Text(t).font(.caption.weight(.semibold)).foregroundStyle(Theme.text)
                                        .padding(.horizontal, 10).padding(.vertical, 5).overlay(RoundedRectangle(cornerRadius: 4, style: .continuous).strokeBorder(Theme.border, lineWidth: 1))
                                }
                            }
                        }
                    }
                } header: { Text("Tags") }
                .listRowBackground(Theme.card)

                if let error { Section { ErrorBanner(message: error) }.listRowBackground(Color.clear) }

                if isEditing {
                    Section {
                        Button("Delete entry", role: .destructive) { confirmDelete = true }
                    }
                    .listRowBackground(Theme.card)
                }
            }
            .screenBackground()
            .navigationTitle(isEditing ? "Edit Entry" : "I Watched…")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { Task { await save() } }.bold().disabled(saving).accessibilityIdentifier("saveLog")
                }
            }
            .sheet(isPresented: $showTerms) { TermsAgreementView { Task { await save() } } }
            .confirmationDialog("Delete this diary entry?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Delete", role: .destructive) {
                    Task {
                        if let id = request.existing?.id { try? await model.backend.deleteLog(id: id) }
                        model.diary = (try? await model.backend.diary(userId: nil)) ?? model.diary
                        model.revision += 1
                        dismiss()
                    }
                }
            }
            .onAppear(perform: prefill)
            .accessibilityIdentifier("logSheet")
        }
    }

    private var tags: [String] {
        var seen = Set<String>()
        return tagsText.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces).lowercased() }
            .filter { !$0.isEmpty && seen.insert($0).inserted }
    }

    private func prefill() {
        if let e = request.existing {
            scopeEpisode = e.episodeNumber != nil
            season = e.seasonNumber ?? 1
            episode = e.episodeNumber ?? 1
            watchedOn = min(e.watchedOn, Date())
            rating = e.rating; liked = e.liked; rewatch = e.rewatch
            review = e.review; spoilers = e.containsSpoilers
            tagsText = e.tags.joined(separator: ", ")
        } else {
            if let ep = request.episodeNumber { scopeEpisode = true; episode = ep; season = request.seasonNumber ?? 1 }
            if let r = model.ratings[request.snapshot.showId], request.episodeNumber == nil { rating = r.rating; liked = r.liked }
            rewatch = model.diary.contains { $0.showId == request.snapshot.showId && $0.episodeNumber == request.episodeNumber }
        }
    }

    private func save() async {
        error = nil
        let text = review.trimmingCharacters(in: .whitespacesAndNewlines)
        if !text.isEmpty {
            if ProfanityFilter.shared.containsProfanity(text) { error = BackendError.profanity.localizedDescription; return }
            if !model.acceptedTerms {
                model.acceptedTerms = (try? await model.backend.hasAcceptedTerms(version: Legal.termsVersion)) ?? false
                if !model.acceptedTerms { showTerms = true; return }
            }
        }
        saving = true; defer { saving = false }
        let draft = LogDraft(id: isEditing ? request.existing?.id : nil, snapshot: request.snapshot,
                             seasonNumber: scopeEpisode ? season : nil, episodeNumber: scopeEpisode ? episode : nil,
                             watchedOn: watchedOn, rating: rating, liked: liked, rewatch: rewatch, review: text,
                             containsSpoilers: spoilers, tags: tags)
        do {
            let entry = try await model.backend.saveLog(draft)
            if scopeEpisode, !model.isWatched(episodeNumber: episode, season: season, showId: request.snapshot.showId) {
                try? await model.backend.setWatched(showId: request.snapshot.showId, season: season, episodes: [episode],
                                                    runtime: request.snapshot.runtimeMinutes, watched: true)
                model.progress = (try? await model.backend.progress()) ?? model.progress
            }
            await model.didSaveLog(entry)
            dismiss()
        } catch { self.error = error.localizedDescription }
    }
}

/// "+" tab: pick a drama to log.
struct LogPickerSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var results: [Drama] = []
    @State private var popular: [Drama] = []
    @State private var opening: Int?

    var body: some View {
        NavigationStack {
            List {
                if query.isEmpty {
                    let watching = model.library.filter { $0.status == .watching }
                    if !watching.isEmpty {
                        Section("Watching") {
                            ForEach(watching) { item in
                                pickRow(id: item.showId, name: item.snapshot.name, path: item.snapshot.posterPath, detail: nextEpisodeText(item)) {
                                    let next = model.watched(showId: item.showId).count + 1
                                    model.openLog(item.snapshot, season: 1, episode: min(next, max(item.snapshot.totalEpisodes, 1)))
                                }
                            }
                        }
                        .listRowBackground(Theme.card)
                    }
                    Section("Popular this week") {
                        ForEach(popular.prefix(8)) { d in pickRow(id: d.id, name: d.name, path: d.posterPath, detail: d.year) { open(d) } }
                    }
                    .listRowBackground(Theme.card)
                } else {
                    ForEach(results) { d in pickRow(id: d.id, name: d.name, path: d.posterPath, detail: d.year) { open(d) } }
                        .listRowBackground(Theme.card)
                }
            }
            .scrollContentBackground(.hidden)
            .screenBackground()
            .navigationTitle("Log a Drama")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search K-dramas")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
            .task { popular = (try? await model.catalog.section(.trending)) ?? [] }
            .task(id: query) {
                guard !query.isEmpty else { results = []; return }
                try? await Task.sleep(for: .milliseconds(250))
                guard !Task.isCancelled else { return }
                results = (try? await model.catalog.search(query)) ?? []
            }
        }
    }

    private func nextEpisodeText(_ item: LibraryItem) -> String {
        "Next: Episode \(model.watched(showId: item.showId).count + 1)"
    }

    private func pickRow(id: Int, name: String, path: String?, detail: String?, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                PosterView(showId: id, title: name, posterPath: path, width: 40)
                VStack(alignment: .leading, spacing: 2) {
                    Text(name).font(.headline).foregroundStyle(Theme.text)
                    if let detail { Text(detail).font(.caption).foregroundStyle(Theme.textDim) }
                }
                Spacer()
                if opening == id { ProgressView() } else { Image(systemName: "plus.circle.fill").foregroundStyle(Theme.rose) }
            }
        }
    }

    private func open(_ d: Drama) {
        opening = d.id
        Task {
            if let detail = try? await model.catalog.detail(id: d.id) { model.openLog(detail.snapshot) }
            opening = nil
        }
    }
}
