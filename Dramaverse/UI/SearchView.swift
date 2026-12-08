import SwiftUI

enum SearchScope: String, CaseIterable, Identifiable {
    case dramas, people, members
    var id: String { rawValue }
    var title: String { rawValue.capitalized }
}

/// Search dramas, cast & crew, and members. Empty query shows browse entry points.
struct SearchView: View {
    @Environment(AppModel.self) private var model
    @State private var query = ""
    @State private var scope: SearchScope = .dramas
    @State private var dramas: [Drama] = []
    @State private var people: [Person] = []
    @State private var members: [PublicProfile] = []
    @State private var searching = false

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                if query.trimmingCharacters(in: .whitespaces).isEmpty {
                    BrowseChips()
                    if !model.catalog.isLive {
                        Text("Try “palace”, “Han” (people) or “mina” (members).").font(.caption).foregroundStyle(Theme.textDim)
                    }
                } else if searching {
                    ProgressView().frame(maxWidth: .infinity).padding(40)
                } else {
                    results
                }
            }
            .padding(16)
        }
        .screenBackground()
        .navigationTitle("Search")
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Dramas, people, members")
        .searchScopes($scope, activation: .automatic) {
            ForEach(SearchScope.allCases) { Text($0.title).tag($0) }
        }
        .task(id: "\(query)|\(scope.rawValue)") { await search() }
        .onAppear { if model.scenario == "search" && query.isEmpty { query = "the" } }
        .accessibilityIdentifier("searchScreen")
    }

    @ViewBuilder private var results: some View {
        switch scope {
        case .dramas:
            if dramas.isEmpty { noResults }
            ForEach(dramas) { d in NavigationLink(value: Route.drama(d.id)) { DramaRow(drama: d) }.buttonStyle(.plain) }
        case .people:
            if people.isEmpty { noResults }
            ForEach(people) { p in
                NavigationLink(value: Route.person(p.id)) { PersonRow(name: p.name, path: p.profilePath, detail: p.knownForDepartment) }.buttonStyle(.plain)
            }
        case .members:
            if members.isEmpty { noResults }
            ForEach(members) { MemberRow(profile: $0) }
        }
    }

    private var noResults: some View {
        EmptyState(symbol: "magnifyingglass", title: "No matches", message: "Try a different spelling or the Korean title.")
    }

    private func search() async {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { dramas = []; people = []; members = []; return }
        searching = true
        try? await Task.sleep(for: .milliseconds(300))
        guard !Task.isCancelled else { return }
        switch scope {
        case .dramas: dramas = (try? await model.catalog.search(q)) ?? []
        case .people: people = (try? await model.catalog.searchPeople(q)) ?? []
        case .members: members = (try? await model.backend.searchMembers(q)) ?? []
        }
        searching = false
    }
}

struct PersonRow: View {
    let name: String
    let path: String?
    var detail: String?
    var body: some View {
        HStack(spacing: 12) {
            PersonPhoto(name: name, path: path, size: 48)
            VStack(alignment: .leading, spacing: 2) {
                Text(name).font(.headline).foregroundStyle(Theme.text)
                if let detail { Text(detail).font(.caption).foregroundStyle(Theme.textDim) }
            }
            Spacer()
            Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(Theme.textDim)
        }
        .padding(.vertical, 10).overlay(alignment: .bottom) { Rule() }
    }
}

struct PersonPhoto: View {
    let name: String
    let path: String?
    var size: CGFloat = 70
    var body: some View {
        Group {
            if let url = TMDBImage.url(path, size: "w185") {
                AsyncImage(url: url) { $0.resizable().scaledToFill() } placeholder: { Theme.elevated }
            } else {
                ZStack { Theme.elevated; Text(String(name.prefix(1))).font(Theme.title(size * 0.36)).foregroundStyle(Theme.roseSoft) }
            }
        }
        .frame(width: size, height: size).clipShape(Circle())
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
                VStack(alignment: .leading, spacing: 18) {
                    HStack(spacing: 16) {
                        PersonPhoto(name: p.name, path: p.profilePath, size: 96)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(p.name).font(Theme.title(26)).foregroundStyle(Theme.text)
                            if let d = p.knownForDepartment { Text(d).font(.subheadline).foregroundStyle(Theme.roseSoft) }
                            if let b = p.placeOfBirth { Text(b).font(.caption).foregroundStyle(Theme.textDim) }
                        }
                    }
                    if let bio = p.biography, !bio.isEmpty { Text(bio).font(.subheadline).foregroundStyle(Theme.text.opacity(0.9)).lineLimit(6) }
                    SectionHeader(title: "K-dramas")
                    let dramas = p.dramas
                    if dramas.isEmpty { Text("No Korean series found.").foregroundStyle(Theme.textDim) }
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 100), spacing: 12)], spacing: 14) {
                        ForEach(dramas) { d in
                            NavigationLink(value: Route.drama(d.id)) {
                                VStack(alignment: .leading, spacing: 4) {
                                    PosterView(showId: d.id, title: d.name, posterPath: d.posterPath)
                                    Text(d.name).font(.caption.weight(.semibold)).foregroundStyle(Theme.text).lineLimit(1)
                                    if let y = d.year { Text(y).font(.caption2).foregroundStyle(Theme.textDim) }
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    TMDBAttribution()
                }
                .padding(16)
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
