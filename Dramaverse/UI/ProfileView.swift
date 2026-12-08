import PhotosUI
import SwiftUI
import UIKit

struct ProfileView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ScrollView {
            if let p = model.profile {
                VStack(spacing: 20) {
                    header(p)
                    plusCard
                    badges
                    statsTeaser
                    if model.isDemoBackend {
                        Text("Demo mode: your account and lists are stored on this iPhone until the KDramaVerse server is connected.")
                            .font(.caption).foregroundStyle(Theme.textDim).multilineTextAlignment(.center)
                    }
                }
                .padding(16)
            } else {
                VStack(spacing: 16) {
                    EmptyState(symbol: "person.crop.circle.badge.plus", title: "Join KDramaVerse",
                               message: "Create a profile to rate dramas, join discussions and get new-episode alerts.")
                    Button("Sign In") { model.showAuth = true }.buttonStyle(PrimaryButtonStyle()).padding(.horizontal, 40)
                    NavigationLink("Settings & Legal", value: Route.settings).foregroundStyle(Theme.roseSoft)
                }
                .padding(.top, 60)
            }
        }
        .screenBackground()
        .navigationTitle("Profile")
        .toolbar {
            if model.profile != nil {
                ToolbarItem(placement: .primaryAction) {
                    NavigationLink(value: Route.settings) { Image(systemName: "gearshape.fill") }.accessibilityLabel("Settings")
                }
            }
        }
        .accessibilityIdentifier("profileScreen")
    }

    private func header(_ p: Profile) -> some View {
        VStack(spacing: 10) {
            AvatarView(profile: p.publicProfile, size: 104)
            UserNameLabel(profile: p.publicProfile, font: Theme.title(26))
            if !p.bio.isEmpty { Text(p.bio).font(.subheadline).foregroundStyle(Theme.textDim).multilineTextAlignment(.center) }
            Text("Member since \(p.createdAt.formatted(.dateTime.month(.wide).year()))").font(.caption).foregroundStyle(Theme.textDim.opacity(0.8))
            NavigationLink(value: Route.editProfile) {
                Label("Edit Profile", systemImage: "pencil").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text)
                    .padding(.horizontal, 18).padding(.vertical, 9).background(Theme.elevated, in: Capsule())
            }
            .accessibilityIdentifier("editProfileButton")
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 18)
        .background(
            RadialGradient(colors: [p.isPlus ? p.nameColor.color.opacity(0.35) : Theme.rose.opacity(0.25), .clear], center: .top, startRadius: 10, endRadius: 260)
        )
        .card(24)
    }

    @ViewBuilder private var plusCard: some View {
        if model.isPlus {
            HStack(spacing: 12) {
                Image(systemName: "crown.fill").font(.title2).foregroundStyle(Theme.plusGradient)
                VStack(alignment: .leading, spacing: 2) {
                    Text("KDramaVerse Plus").font(.headline).foregroundStyle(Theme.text)
                    Text("Ad-free · extended stats · exclusive perks").font(.caption).foregroundStyle(Theme.textDim)
                }
                Spacer()
                Button("Manage") { model.showPaywall = true }.font(.subheadline.weight(.semibold)).foregroundStyle(Theme.roseSoft)
            }
            .padding(14).card()
        } else {
            Button { model.showPaywall = true } label: {
                HStack(spacing: 12) {
                    Image(systemName: "crown.fill").font(.title2).foregroundStyle(Theme.plumDeep)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Get KDramaVerse Plus").font(.headline).foregroundStyle(Theme.plumDeep)
                        Text("No ads, extended stats, GIF avatars & name colors").font(.caption).foregroundStyle(Theme.plumDeep.opacity(0.8))
                    }
                    Spacer()
                    Image(systemName: "chevron.right").foregroundStyle(Theme.plumDeep)
                }
                .padding(14)
                .background(Theme.plusGradient, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            }
            .accessibilityIdentifier("plusUpsell")
        }
    }

    private var badges: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "Badges")
            let earned = model.allBadges
            if earned.isEmpty { Text("Write a review or finish a drama to earn your first badge.").font(.subheadline).foregroundStyle(Theme.textDim) }
            let locked = BadgeCatalog.all.filter { b in !earned.contains(b) }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 8, alignment: .leading)], alignment: .leading, spacing: 8) {
                ForEach(earned) { BadgeChip(badge: $0) }
                ForEach(locked) { b in
                    BadgeChip(badge: b).opacity(0.35)
                        .overlay(alignment: .topTrailing) { Image(systemName: "lock.fill").font(.system(size: 9)).foregroundStyle(Theme.textDim) }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var statsTeaser: some View {
        let s = model.stats
        return VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "Your Stats", action: "See all") { model.profilePath.append(Route.stats) }
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                tile("play.rectangle.fill", "\(s.episodesWatched)", "Episodes watched")
                tile("clock.fill", String(format: "%.0f h", s.hoursWatched), "Time watched")
                tile("checkmark.seal.fill", "\(s.completed)", "Completed")
                tile("star.fill", s.averageRating.map { String(format: "%.1f", $0) } ?? "–", "Average rating")
            }
        }
    }

    private func tile(_ symbol: String, _ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: symbol).foregroundStyle(Theme.roseSoft)
            Text(value).font(Theme.title(24)).foregroundStyle(Theme.text)
            Text(label).font(.caption).foregroundStyle(Theme.textDim)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14).card()
    }
}

/// Simple wrapping layout for chips.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, rowH: CGFloat = 0, maxX: CGFloat = 0
        for v in subviews {
            let s = v.sizeThatFits(.unspecified)
            if x > 0 && x + s.width > width { x = 0; y += rowH + spacing; rowH = 0 }
            x += s.width + spacing; rowH = max(rowH, s.height); maxX = max(maxX, x - spacing)
        }
        return CGSize(width: min(maxX, width), height: y + rowH)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowH: CGFloat = 0
        for v in subviews {
            let s = v.sizeThatFits(.unspecified)
            if x > bounds.minX && x + s.width > bounds.maxX { x = bounds.minX; y += rowH + spacing; rowH = 0 }
            v.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(s))
            x += s.width + spacing; rowH = max(rowH, s.height)
        }
    }
}

struct EditProfileView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var username = ""
    @State private var bio = ""
    @State private var color: NameColor = .standard
    @State private var aura: AvatarAura = .none
    @State private var photo: PhotosPickerItem?
    @State private var uploading = false
    @State private var error: String?

    var body: some View {
        Form {
            Section {
                VStack(spacing: 12) {
                    AvatarView(profile: preview, size: 96)
                    HStack(spacing: 12) {
                        let pickerTitle = uploading ? "Uploading…" : "Change Photo"
                        PhotosPicker(selection: $photo, matching: .images) {
                            Label(pickerTitle, systemImage: "photo.on.rectangle")
                        }
                        .disabled(uploading)
                        if model.profile?.avatarURL != nil {
                            Button("Remove", role: .destructive) {
                                model.run { model.profile = try await model.backend.removeAvatar() }
                            }
                        }
                    }
                    .font(.subheadline.weight(.semibold))
                    Text(model.isPlus ? "Photos and animated GIFs (up to 5 MB)." : "Photos are free. Animated GIF avatars come with Plus.")
                        .font(.caption).foregroundStyle(Theme.textDim)
                }
                .frame(maxWidth: .infinity)
                .buttonStyle(.borderless)
            }
            .listRowBackground(Theme.card)

            Section("Profile") {
                TextField("Username", text: $username).textInputAutocapitalization(.never).autocorrectionDisabled()
                TextField("Bio", text: $bio, axis: .vertical).lineLimit(2...4)
            }
            .listRowBackground(Theme.card)

            Section {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 4), spacing: 12) {
                    ForEach(NameColor.allCases) { c in
                        Button { pick(premium: c.isPremium) { color = c } } label: {
                            ZStack {
                                Circle().fill(c.color).frame(width: 40, height: 40)
                                if color == c { Circle().strokeBorder(.white, lineWidth: 3).frame(width: 46, height: 46) }
                                if c.isPremium && !model.isPlus { Image(systemName: "lock.fill").font(.caption).foregroundStyle(Theme.plumDeep) }
                            }
                            .frame(height: 48)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(c.rawValue) name color")
                    }
                }
            } header: { HStack { Text("Username color"); PlusTag() } }
            .listRowBackground(Theme.card)

            Section {
                ForEach(AvatarAura.allCases) { a in
                    Button { pick(premium: a.isPremium) { aura = a } } label: {
                        HStack {
                            Text(a.title).foregroundStyle(Theme.text)
                            Spacer()
                            if a.isPremium && !model.isPlus { Image(systemName: "lock.fill").foregroundStyle(Theme.textDim) }
                            if aura == a { Image(systemName: "checkmark").foregroundStyle(Theme.rose) }
                        }
                    }
                }
            } header: { HStack { Text("Animated avatar frame"); PlusTag() } }
            .listRowBackground(Theme.card)

            if let error { Section { ErrorBanner(message: error) }.listRowBackground(Color.clear) }
        }
        .screenBackground()
        .navigationTitle("Edit Profile")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) { Button("Save") { save() }.bold() }
        }
        .onAppear {
            guard let p = model.profile else { return }
            username = p.username; bio = p.bio; color = p.nameColor; aura = p.aura
        }
        .onChange(of: photo) { _, item in
            guard let item else { return }
            Task { await upload(item) }
        }
    }

    private var preview: PublicProfile? {
        guard var p = model.profile?.publicProfile else { return nil }
        p.username = username.isEmpty ? p.username : username
        p.nameColor = color
        p.aura = aura
        return p
    }

    private func pick(premium: Bool, _ apply: () -> Void) {
        if premium && !model.isPlus { model.showPaywall = true } else { apply() }
    }

    private func upload(_ item: PhotosPickerItem) async {
        error = nil
        uploading = true; defer { uploading = false; photo = nil }
        guard let data = try? await item.loadTransferable(type: Data.self) else { error = "Couldn't read that image."; return }
        let isGIF = GIFDecoder.isGIF(data)
        if isGIF && !model.isPlus { model.showPaywall = true; return }
        let payload: Data
        if isGIF {
            guard data.count <= 5_000_000 else { error = "GIFs must be under 5 MB."; return }
            payload = data
        } else {
            guard let image = UIImage(data: data), let jpeg = image.squareThumbnail(512)?.jpegData(compressionQuality: 0.85) else { error = "Couldn't read that image."; return }
            payload = jpeg
        }
        do { model.profile = try await model.backend.uploadAvatar(payload, isGIF: isGIF) } catch { self.error = error.localizedDescription }
    }

    private func save() {
        error = nil
        guard let p = model.profile else { return }
        let update = ProfileUpdate(username: username == p.username ? nil : username, bio: bio == p.bio ? nil : bio,
                                   nameColor: color == p.nameColor ? nil : color, aura: aura == p.aura ? nil : aura)
        Task {
            do {
                model.profile = try await model.backend.updateProfile(update)
                dismiss()
            } catch { self.error = error.localizedDescription }
        }
    }
}

extension UIImage {
    func squareThumbnail(_ side: CGFloat) -> UIImage? {
        let s = min(size.width, size.height)
        guard s > 0 else { return nil }
        let scale = side / s
        let target = CGSize(width: size.width * scale, height: size.height * scale)
        let format = UIGraphicsImageRendererFormat(); format.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { _ in
            draw(in: CGRect(x: (side - target.width) / 2, y: (side - target.height) / 2, width: target.width, height: target.height))
        }
    }
}

struct PublicProfileView: View {
    @Environment(AppModel.self) private var model
    let userId: UUID
    @State private var profile: PublicProfile?
    @State private var reporting = false

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                AvatarView(profile: profile, size: 96)
                UserNameLabel(profile: profile, font: Theme.title(24))
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 8)], spacing: 8) { ForEach((profile?.badges ?? []).compactMap(BadgeCatalog.info)) { BadgeChip(badge: $0) } }
            }
            .frame(maxWidth: .infinity)
            .padding(24)
        }
        .screenBackground()
        .navigationTitle(profile?.username ?? "")
        .toolbar {
            if let profile, profile.id != model.userID {
                ToolbarItem(placement: .primaryAction) {
                    ContentMenu(target: .user, id: profile.id, authorId: profile.id, onChange: { model.communityPath = NavigationPath() }, reporting: $reporting)
                }
            }
        }
        .sheet(isPresented: $reporting) { ReportSheet(target: .user, id: userId) }
        .task { profile = try? await model.backend.profile(id: userId) }
    }
}
