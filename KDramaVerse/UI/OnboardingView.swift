import SwiftUI

/// 3-screen journal onboarding (Welcome + Genre picks + Byline/Username setup)
/// wired cleanly into KDramaVerse's live TVmaze catalog and optional Supabase sign-in.
struct OnboardingView: View {
    @Environment(AppModel.self) private var model
    @AppStorage("kdramaverse.hasOnboarded") private var hasOnboarded = false
    @AppStorage("kdramaverse.favoriteGenres") private var savedGenres = ""
    @AppStorage("kdramaverse.pendingUsername") private var savedUsername = ""
    @AppStorage("kdramaverse.pendingDisplayName") private var savedDisplayName = ""

    @State private var page = 0
    @State private var username = ""
    @State private var displayName = ""
    @State private var selectedGenres: [String] = []
    @State private var trending: [Drama] = []

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Wordmark(height: 28)
                Spacer()
                Button("Skip") { finish() }
                    .font(Theme.small)
                    .foregroundStyle(Theme.inkSoft)
                    .frame(minHeight: 44)
            }
            .padding(.horizontal, Theme.Space.m)
            Hairline()

            TabView(selection: $page) {
                pageOne.tag(0)
                pageTwo.tag(1)
                pageThree.tag(2)
            }
            .tabViewStyle(.page(indexDisplayMode: .always))

            VStack(spacing: Theme.Space.s) {
                Button(page == 2 ? "Start tracking" : "Continue") {
                    if page == 2 { finish() }
                    else { withAnimation { page += 1 } }
                }
                .buttonStyle(PrimaryButtonStyle())

                if page == 2 && !model.signedIn {
                    Button("Sign in with Apple or Email") {
                        finish(openAuth: true)
                    }
                    .buttonStyle(SecondaryButtonStyle())
                }

                Text("Metadata only. No video is hosted here — watch anywhere, log it here.")
                    .font(Theme.caption)
                    .foregroundStyle(Theme.inkSoft)
                    .multilineTextAlignment(.center)
            }
            .padding(.horizontal, Theme.Space.m)
            .padding(.bottom, Theme.Space.l)
        }
        .screenBackground()
        .task {
            trending = (try? await model.catalog.section(.trending)) ?? []
        }
    }

    private var pageOne: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Space.m) {
                Text("A diary for\nKorean dramas")
                    .font(Theme.display(36))
                    .foregroundStyle(Theme.ink)
                Text("Log every episode, rate with half stars, and keep the lists you would hand a friend. Your taste, on the record.")
                    .font(Theme.reading(16))
                    .foregroundStyle(Theme.inkSoft)
                    .lineSpacing(4)

                if !trending.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(alignment: .top, spacing: Theme.Space.m) {
                            ForEach(trending.prefix(8)) { drama in
                                PosterView(showId: drama.id, title: drama.name, subtitle: drama.originalName, posterPath: drama.posterPath, width: 96)
                            }
                        }
                        .padding(.horizontal, Theme.Space.m)
                    }
                    .padding(.horizontal, -Theme.Space.m)
                }
            }
            .padding(Theme.Space.m)
        }
    }

    private var pageTwo: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Space.m) {
                Text("What do you\nreach for?")
                    .font(Theme.display(36))
                    .foregroundStyle(Theme.ink)
                Text("Pick a few genres. They shape your journal shelves and help you jump straight into what you love.")
                    .font(Theme.reading(16))
                    .foregroundStyle(Theme.inkSoft)
                    .lineSpacing(4)

                OnboardingFlowChips(
                    genres: GenreCatalog.browsable.map(\.name),
                    selected: $selectedGenres
                )
            }
            .padding(Theme.Space.m)
        }
    }

    private var pageThree: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Space.m) {
                Text("Claim your\nbyline")
                    .font(Theme.display(36))
                    .foregroundStyle(Theme.ink)
                Text("Your username sits beside every review and post. Colors, animated avatars and badges live in Edit profile.")
                    .font(Theme.reading(16))
                    .foregroundStyle(Theme.inkSoft)
                    .lineSpacing(4)

                field("Display name", text: $displayName, prompt: "Your name")
                field("Username", text: $username, prompt: "username")

                if !cleanedUsername.isEmpty {
                    Text("@\(cleanedUsername)")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Theme.persimmon)
                }
            }
            .padding(Theme.Space.m)
        }
    }

    private func field(_ label: String, text: Binding<String>, prompt: String) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.xs) {
            Text(label.uppercased())
                .font(Theme.microLabel)
                .tracking(1.4)
                .foregroundStyle(Theme.inkSoft)
            TextField(prompt, text: text)
                .textInputAutocapitalization(label == "Username" ? .never : .words)
                .autocorrectionDisabled(label == "Username")
                .padding(.horizontal, 12)
                .frame(minHeight: 44)
                .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.Radius.medium))
                .overlay(
                    RoundedRectangle(cornerRadius: Theme.Radius.medium)
                        .strokeBorder(Theme.hairline, lineWidth: 1)
                )
        }
    }

    private var cleanedUsername: String {
        username.trimmingCharacters(in: .whitespaces)
            .replacingOccurrences(of: " ", with: "_")
            .replacingOccurrences(of: "@", with: "")
            .lowercased()
    }

    private func finish(openAuth: Bool = false) {
        if !selectedGenres.isEmpty {
            savedGenres = selectedGenres.joined(separator: ",")
        }
        if !cleanedUsername.isEmpty {
            savedUsername = cleanedUsername
        }
        let name = displayName.trimmingCharacters(in: .whitespaces)
        if !name.isEmpty {
            savedDisplayName = name
        }
        hasOnboarded = true
        if openAuth {
            model.showAuth = true
        }
        Task { await model.enableEpisodeAlerts(prompt: true) }
    }
}

private struct OnboardingFlowChips: View {
    let genres: [String]
    @Binding var selected: [String]

    var body: some View {
        let rows = stride(from: 0, to: genres.count, by: 3).map {
            Array(genres[$0..<min($0 + 3, genres.count)])
        }
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                HStack(spacing: Theme.Space.s) {
                    ForEach(row, id: \.self) { genre in
                        Button(genre) {
                            if let index = selected.firstIndex(of: genre) {
                                selected.remove(at: index)
                            } else {
                                selected.append(genre)
                            }
                        }
                        .buttonStyle(ChipStyle(selected: selected.contains(genre)))
                    }
                    Spacer()
                }
            }
        }
    }
}
