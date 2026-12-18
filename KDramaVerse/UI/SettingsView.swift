import SwiftUI

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @AppStorage("kdramaverse.appearance") private var appearance = "System"
    @State private var confirmDelete = false
    @State private var deleting = false

    var body: some View {
        List {
            Section("Appearance") {
                Picker("Theme", selection: $appearance) {
                    Text("System").tag("System")
                    Text("Light (paper)").tag("Light")
                    Text("Dark (ink)").tag("Dark")
                }
            }
            .listRowBackground(Theme.surface)

            if let p = model.profile {
                Section("Notifications") {
                    Toggle("New episode alerts", isOn: Binding(get: { p.notifyNewEpisodes }, set: { on in
                        model.run {
                            model.profile = try await model.backend.updateProfile(ProfileUpdate(notifyNewEpisodes: on))
                            if on { await model.enableEpisodeAlerts(prompt: true) }
                        }
                    }))
                    .tint(Theme.rose)
                    Text("Get a notification when a new episode of a drama on your Watching list airs.").font(.caption).foregroundStyle(Theme.textDim)
                }
                .listRowBackground(Theme.card)
            }

            Section("KDramaVerse Plus") {
                Button(model.isPlus ? "Manage Plus" : "Get KDramaVerse Plus") { model.showPaywall = true }
                Button("Restore Purchases") { Task { await model.store.restore() } }
            }
            .listRowBackground(Theme.card)

            if model.signedIn {
                Section("Community") {
                    NavigationLink("Blocked Users", value: Route.blocked)
                    NavigationLink("Community Guidelines", value: Route.legal(.community))
                }
                .listRowBackground(Theme.card)
            }

            Section("About") {
                NavigationLink("Privacy Policy", value: Route.legal(.privacy))
                NavigationLink("Terms of Use (EULA)", value: Route.legal(.terms))
                Link("Contact Support", destination: URL(string: "mailto:\(AppConfig.supportEmail)")!)
                VStack(alignment: .leading, spacing: 6) {
                    Text("Data from TVmaze").font(.subheadline.weight(.semibold))
                    Text("Show information and images come from TVmaze.com and are licensed CC BY-SA 4.0. KDramaVerse only stores show information (titles, air dates, your lists and ratings). It does not host or stream any video.")
                        .font(.caption).foregroundStyle(Theme.textDim)
                    HStack(spacing: 16) {
                        Link("tvmaze.com", destination: AppConfig.tvmazeURL).font(.caption.weight(.semibold))
                        Link("CC BY-SA 4.0", destination: AppConfig.tvmazeLicenseURL).font(.caption.weight(.semibold))
                    }
                }
                .padding(.vertical, 4)
                HStack {
                    Wordmark(height: 22)
                    Spacer()
                    Text("Version \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0")")
                        .font(Theme.caption).foregroundStyle(Theme.inkSoft)
                }
            }
            .listRowBackground(Theme.card)

            if model.signedIn {
                Section {
                    Button("Sign Out") { Task { await model.signOut() } }
                    Button(role: .destructive) { confirmDelete = true } label: {
                        if deleting { ProgressView() } else { Text("Delete Account") }
                    }
                    .accessibilityIdentifier("deleteAccountButton")
                } footer: {
                    Text("Deleting your account permanently removes your profile, lists, progress, reviews, posts and avatar. Cancel any Plus subscription separately in your App Store settings.")
                }
                .listRowBackground(Theme.card)
            }
        }
        .screenBackground()
        .navigationTitle("Settings")
        .confirmationDialog("Delete your account?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete Account Permanently", role: .destructive) {
                deleting = true
                model.run {
                    defer { deleting = false }
                    try await model.deleteAccount()
                }
            }
        } message: {
            Text("This can't be undone. All of your data will be deleted.")
        }
    }
}

struct BlockedUsersView: View {
    @Environment(AppModel.self) private var model
    @State private var users: [PublicProfile] = []

    var body: some View {
        List {
            if users.isEmpty { Text("You haven't blocked anyone.").foregroundStyle(Theme.textDim).listRowBackground(Color.clear) }
            ForEach(users) { u in
                HStack {
                    AvatarView(profile: u, size: 32)
                    UserNameLabel(profile: u)
                    Spacer()
                    Button("Unblock") {
                        model.run { try await model.backend.unblock(userId: u.id); users = try await model.backend.blockedUsers() }
                    }
                    .buttonStyle(.borderless).foregroundStyle(Theme.roseSoft)
                }
                .listRowBackground(Theme.card)
            }
        }
        .screenBackground()
        .navigationTitle("Blocked Users")
        .task { users = (try? await model.backend.blockedUsers()) ?? [] }
    }
}

struct LegalDocView: View {
    let doc: LegalDoc
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                ForEach(Array(paragraphs.enumerated()), id: \.offset) { _, line in
                    if line.hasPrefix("# ") {
                        Text(line.dropFirst(2)).font(Theme.title(26)).foregroundStyle(Theme.text)
                    } else if line.hasPrefix("## ") {
                        Text(line.dropFirst(3)).font(Theme.title(19)).foregroundStyle(Theme.text).padding(.top, 8)
                    } else {
                        Text((try? AttributedString(markdown: line, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(line))
                            .font(.subheadline).foregroundStyle(Theme.text.opacity(0.9))
                    }
                }
            }
            .padding(20)
        }
        .screenBackground()
        .navigationTitle(doc.title)
        .navigationBarTitleDisplayMode(.inline)
    }

    private var paragraphs: [String] {
        guard let url = Bundle.main.url(forResource: doc.file, withExtension: "md"),
              let text = try? String(contentsOf: url, encoding: .utf8) else { return ["This document couldn't be loaded."] }
        return text.components(separatedBy: "\n\n").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
    }
}
