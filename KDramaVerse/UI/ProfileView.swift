import PhotosUI
import SwiftUI
import UIKit

/// Profile tab: the signed-in member's profile (or a sign-in prompt).
struct MyProfileView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Group {
            if let me = model.userID, model.profile != nil {
                MemberProfileView(userId: me)
            } else {
                ScrollView {
                    VStack(spacing: 16) {
                        EmptyState(symbol: "person.crop.circle.badge.plus", title: "Join KDramaVerse",
                                   message: "Keep a diary of every drama and episode, rate in half-stars, write reviews, make lists and follow friends.")
                        Button("Sign In") { model.showAuth = true }.buttonStyle(PrimaryButtonStyle()).padding(.horizontal, 40)
                        NavigationLink("Settings & Legal", value: Route.settings).foregroundStyle(Theme.accent)
                    }
                    .padding(.top, 60)
                }
                .screenBackground()
                .navigationTitle("Profile")
            }
        }
        .accessibilityIdentifier("profileScreen")
    }
}

enum ProfileTab: String, CaseIterable, Identifiable {
    case watchlist, diary, reviews, lists, likes
    var id: String { rawValue }
    var title: String { rawValue.capitalized }
}

/// Any member's profile: Top 4, recent activity, stats, follow graph and Watchlist / Diary / Reviews / Lists / Likes.
struct MemberProfileView: View {
    @Environment(AppModel.self) private var model
    let userId: UUID
    @State private var summary: MemberSummary?
    @State private var diary: [LogEntry] = []
    @State private var watchlist: [DramaSnapshot] = []
    @State private var lists: [CustomList] = []
    @State private var likedDramas: [DramaSnapshot] = []
    @State private var likedReviews: [LogEntry] = []
    @State private var likedLists: [CustomList] = []
    @State private var tab: ProfileTab = .diary
    @State private var reporting = false
    @State private var editingFavorites = false
    @State private var error: String?

    private var isMe: Bool { userId == model.userID }

    var body: some View {
        ScrollView {
            if let s = summary {
                VStack(alignment: .leading, spacing: 28) {
                    header(s)
                    favorites(s)
                    if !diary.isEmpty { recent }
                    if isMe { ownExtras }
                    ratingsSpread
                    VStack(alignment: .leading, spacing: 12) {
                        SegmentBar(items: ProfileTab.allCases, selection: $tab) { $0.title }.padding(.horizontal, -16)
                        tabContent
                    }
                }
                .padding(16)
            } else if let error {
                EmptyState(symbol: "person.crop.circle.badge.exclamationmark", title: "Couldn't load profile", message: error).padding(.top, 80)
            } else {
                ProgressView().frame(maxWidth: .infinity).padding(80)
            }
        }
        .screenBackground()
        .navigationTitle(summary?.profile.username ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if isMe {
                ToolbarItem(placement: .primaryAction) {
                    NavigationLink(value: Route.settings) { Image(systemName: "gearshape") }.accessibilityLabel("Settings")
                }
            } else if summary != nil {
                ToolbarItem(placement: .primaryAction) {
                    ContentMenu(target: .user, id: userId, authorId: userId, onChange: { model.revision += 1 }, reporting: $reporting)
                }
            }
        }
        .sheet(isPresented: $reporting) { ReportSheet(target: .user, id: userId) }
        .sheet(isPresented: $editingFavorites) { FavoritesEditor(initial: summary?.favorites ?? []) { Task { await load() } } }
        .task(id: "\(model.revision)-\(model.followingIDs.contains(userId))") { await load() }
        .task(id: tab) { await loadLikes() }
        .refreshable { await load() }
        .accessibilityIdentifier(isMe ? "myProfileScreen" : "memberScreen")
    }

    // MARK: Sections

    private func header(_ s: MemberSummary) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center, spacing: 16) {
                AvatarView(profile: s.profile, size: 76)
                VStack(alignment: .leading, spacing: 4) {
                    UserNameLabel(profile: s.profile, font: Theme.display(30, relativeTo: .largeTitle))
                    if !s.bio.isEmpty { Text(s.bio).font(Theme.readingItalic(15)).foregroundStyle(Theme.textMuted).fixedSize(horizontal: false, vertical: true) }
                }
                Spacer(minLength: 0)
            }
            if isMe {
                NavigationLink(value: Route.editProfile) {
                    Text("Edit profile").font(.system(size: 14, weight: .semibold)).foregroundStyle(Theme.text)
                        .padding(.horizontal, 16).padding(.vertical, 8)
                        .overlay(RoundedRectangle(cornerRadius: 4, style: .continuous).strokeBorder(Theme.border, lineWidth: 1))
                }
                .accessibilityIdentifier("editProfileButton")
            } else {
                FollowButton(userId: userId)
            }
            HStack(spacing: 0) {
                count("\(s.dramasWatched)", "Dramas", nil)
                count("\(s.thisYear)", "This year", nil)
                count("\(s.listCount)", "Lists", nil)
                count("\(s.following)", "Following", .following(userId))
                count("\(s.followers)", "Followers", .followers(userId))
            }
            .padding(.vertical, 12)
            .overlay(alignment: .top) { Rule() }
            .overlay(alignment: .bottom) { Rule() }
        }
    }

    @ViewBuilder private func count(_ value: String, _ label: String, _ route: Route?) -> some View {
        let content = VStack(spacing: 2) {
            Text(value).font(Theme.display(22, relativeTo: .title3)).monospacedDigit().foregroundStyle(Theme.text)
            Text(label).font(.system(size: 11)).foregroundStyle(Theme.textMuted)
        }
        .frame(maxWidth: .infinity)
        if let route { NavigationLink(value: route) { content }.buttonStyle(.plain) } else { content }
    }

    private func favorites(_ s: MemberSummary) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Favorite Dramas").eyebrow()
                Spacer()
                if isMe { Button("Edit") { editingFavorites = true }.font(.caption.weight(.bold)).foregroundStyle(Theme.roseSoft) }
            }
            HStack(spacing: 10) {
                ForEach(0..<4, id: \.self) { i in
                    if i < s.favorites.count {
                        NavigationLink(value: Route.drama(s.favorites[i].showId)) {
                            PosterView(showId: s.favorites[i].showId, title: s.favorites[i].name, posterPath: s.favorites[i].posterPath)
                        }
                        .buttonStyle(.plain)
                    } else {
                        RoundedRectangle(cornerRadius: 3).strokeBorder(Theme.border, style: StrokeStyle(lineWidth: 1, dash: [3, 3])).aspectRatio(2 / 3, contentMode: .fit)
                            .overlay(Image(systemName: isMe ? "plus" : "heart").foregroundStyle(Theme.textMuted))
                            .onTapGesture { if isMe { editingFavorites = true } }
                    }
                }
            }
        }
        .accessibilityIdentifier("topFour")
    }

    private var recent: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Recent Activity").eyebrow()
                Spacer()
                NavigationLink("All", value: Route.diary(userId)).font(.caption.weight(.bold)).foregroundStyle(Theme.roseSoft)
            }
            HStack(alignment: .top, spacing: 10) {
                ForEach(diary.prefix(4)) { e in
                    NavigationLink(value: Route.review(e.id)) {
                        VStack(alignment: .leading, spacing: 4) {
                            PosterView(showId: e.showId, title: e.showName, posterPath: e.posterPath)
                            HStack(spacing: 3) {
                                StarsView(rating10: e.rating, size: 8)
                                if e.liked { Image(systemName: "heart.fill").font(.system(size: 8)).foregroundStyle(Theme.signal) }
                                if e.hasReview { Image(systemName: "text.alignleft").font(.system(size: 8)).foregroundStyle(Theme.textDim) }
                            }
                        }
                    }
                    .buttonStyle(.plain)
                }
                ForEach(0..<max(0, 4 - diary.prefix(4).count), id: \.self) { _ in Color.clear.aspectRatio(2 / 3, contentMode: .fit) }
            }
        }
    }

    @ViewBuilder private var ownExtras: some View {
        plusCard
        let st = model.stats
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Stats").eyebrow()
                Spacer()
                NavigationLink("See all", value: Route.stats).font(.system(size: 13, weight: .medium)).foregroundStyle(Theme.accent)
            }
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                tile("\(st.episodesWatched)", "Episodes")
                tile(String(format: "%.0f h", st.hoursWatched), "Watched")
                tile(st.averageRating.map { String(format: "%.1f★", $0) } ?? "–", "Avg rating")
            }
            linkRow("\(String(st.year)) Year in Review", trailing: nil, plus: !model.isPlus, id: "yearInReviewLink", route: .yearInReview)
            linkRow("Watching & episode tracker", trailing: "\(model.library.filter { $0.status == .watching }.count)", plus: false, id: "trackerLink", route: .tracking)
            badges
        }
    }

    private func linkRow(_ title: String, trailing: String?, plus: Bool, id: String, route: Route) -> some View {
        NavigationLink(value: route) {
            HStack {
                Text(title).font(Theme.display(18, relativeTo: .headline)).foregroundStyle(Theme.text)
                if plus { PlusTag() }
                Spacer()
                if let trailing { Text(trailing).monospacedDigit().foregroundStyle(Theme.textMuted) }
                Text("→").foregroundStyle(Theme.accent)
            }
            .padding(.vertical, 12)
            .overlay(alignment: .top) { Rule() }
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(id)
    }

    private func tile(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(Theme.display(26, relativeTo: .title2)).monospacedDigit().foregroundStyle(Theme.text).minimumScaleFactor(0.7).lineLimit(1)
            Text(label).font(.system(size: 11)).foregroundStyle(Theme.textMuted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private var plusCard: some View {
        if model.isPlus {
            HStack(spacing: 12) {
                Text("KDramaVerse Plus").font(Theme.display(18, relativeTo: .headline)).foregroundStyle(Theme.accent)
                Spacer()
                Button("Manage") { model.showPaywall = true }.font(.system(size: 14, weight: .medium)).foregroundStyle(Theme.accent)
            }
            .padding(.vertical, 12)
            .overlay(alignment: .top) { Rule() }
        } else {
            Button { model.showPaywall = true } label: {
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Get KDramaVerse Plus").font(Theme.display(19, relativeTo: .headline)).foregroundStyle(Theme.onAccent)
                        Text("No ads, Year in Review, GIF avatars and name colors").font(.system(size: 13)).foregroundStyle(Theme.onAccent.opacity(0.85))
                    }
                    Spacer()
                    Text("→").font(.system(size: 20, weight: .semibold)).foregroundStyle(Theme.onAccent)
                }
                .padding(14)
                .background(Theme.accent, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            }
            .accessibilityIdentifier("plusUpsell")
        }
    }

    private var badges: some View {
        let earned = model.allBadges
        return VStack(alignment: .leading, spacing: 8) {
            Text("Badges").eyebrow()
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 8, alignment: .leading)], alignment: .leading, spacing: 8) {
                ForEach(earned) { BadgeChip(badge: $0) }
                ForEach(BadgeCatalog.all.filter { !earned.contains($0) }) { b in BadgeChip(badge: b).opacity(0.35) }
            }
        }
    }

    private var memberHistogram: RatingHistogram? {
        let rated = diary.filter { $0.episodeNumber == nil }.compactMap(\.rating)
        guard !rated.isEmpty else { return nil }
        var counts = Array(repeating: 0, count: 10)
        for r in rated where (1...10).contains(r) { counts[r - 1] += 1 }
        return RatingHistogram(counts: counts, likes: diary.filter(\.liked).count, watched: Set(diary.map(\.showId)).count)
    }

    @ViewBuilder private var ratingsSpread: some View {
        if let h = memberHistogram {
            VStack(alignment: .leading, spacing: 8) {
                Text("Ratings").eyebrow()
                RatingHistogramView(histogram: h)
            }
        }
    }

    // MARK: Tabs

    @ViewBuilder private var tabContent: some View {
        switch tab {
        case .watchlist:
            if watchlist.isEmpty { EmptyState(symbol: "bookmark", title: "Watchlist is empty", message: isMe ? "Tap the bookmark on any drama to save it for later." : "") }
            posterGrid(watchlist)
        case .diary:
            if diary.isEmpty { EmptyState(symbol: "book.closed", title: "No diary entries", message: isMe ? "Tap + to log a drama or an episode." : "") }
            VStack(spacing: 8) {
                ForEach(diary.prefix(12)) { e in
                    NavigationLink(value: Route.review(e.id)) { DiaryRow(entry: e).padding(.vertical, 10).overlay(alignment: .bottom) { Rule() } }.buttonStyle(.plain)
                }
                if diary.count > 12 { NavigationLink("Full diary", value: Route.diary(userId)).foregroundStyle(Theme.roseSoft) }
            }
        case .reviews:
            let reviews = diary.filter(\.hasReview)
            if reviews.isEmpty { EmptyState(symbol: "text.quote", title: "No reviews yet", message: "") }
            ForEach(reviews) { ReviewCard(entry: $0) }
        case .lists:
            if isMe { Button { model.newList() } label: { Label("New list", systemImage: "plus") }.buttonStyle(PrimaryButtonStyle()).accessibilityIdentifier("newListButton") }
            if lists.isEmpty { EmptyState(symbol: "list.star", title: "No lists yet", message: "") }
            ForEach(lists) { ListCard(list: $0, showOwner: false) }
        case .likes:
            if likedDramas.isEmpty && likedReviews.isEmpty && likedLists.isEmpty { EmptyState(symbol: "heart", title: "No likes yet", message: "") }
            if !likedDramas.isEmpty {
                Text("Dramas").eyebrow()
                posterGrid(likedDramas)
            }
            if !likedReviews.isEmpty {
                Text("Reviews").eyebrow()
                ForEach(likedReviews) { ReviewCard(entry: $0) }
            }
            if !likedLists.isEmpty {
                Text("Lists").eyebrow()
                ForEach(likedLists) { ListCard(list: $0) }
            }
        }
    }

    private func posterGrid(_ items: [DramaSnapshot]) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 10) {
            ForEach(items, id: \.showId) { s in
                NavigationLink(value: Route.drama(s.showId)) { PosterView(showId: s.showId, title: s.name, posterPath: s.posterPath) }.buttonStyle(.plain)
            }
        }
    }

    // MARK: Loading

    private func load() async {
        do {
            summary = try await model.backend.member(userId: userId)
            error = nil
        } catch { self.error = error.localizedDescription }
        async let d = try? model.backend.diary(userId: userId)
        async let w = try? model.backend.watchlist(userId: userId)
        async let l = try? model.backend.lists(ownerId: userId)
        diary = await d ?? []
        watchlist = await w ?? []
        lists = await l ?? []
    }

    private func loadLikes() async {
        guard tab == .likes else { return }
        async let a = try? model.backend.likedDramas(userId: userId)
        async let b = try? model.backend.likedReviews(userId: userId)
        async let c = try? model.backend.likedLists(userId: userId)
        likedDramas = await a ?? []
        likedReviews = await b ?? []
        likedLists = await c ?? []
    }
}

/// Pick up to four favorite dramas for the profile.
struct FavoritesEditor: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State var favorites: [DramaSnapshot]
    var onSaved: () -> Void
    @State private var picking = false

    init(initial: [DramaSnapshot], onSaved: @escaping () -> Void) {
        _favorites = State(initialValue: initial)
        self.onSaved = onSaved
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(favorites, id: \.showId) { s in
                        HStack(spacing: 12) {
                            PosterView(showId: s.showId, title: s.name, posterPath: s.posterPath, width: 36)
                            Text(s.name).foregroundStyle(Theme.text)
                        }
                    }
                    .onMove { favorites.move(fromOffsets: $0, toOffset: $1) }
                    .onDelete { favorites.remove(atOffsets: $0) }
                    if favorites.count < 4 {
                        Button { picking = true } label: { Label("Add a favorite", systemImage: "plus.circle.fill") }.foregroundStyle(Theme.roseSoft)
                    }
                } footer: { Text("Your Top 4 shows at the top of your profile.") }
                .listRowBackground(Theme.card)
            }
            .environment(\.editMode, .constant(.active))
            .scrollContentBackground(.hidden)
            .screenBackground()
            .navigationTitle("Favorite Dramas")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        model.run {
                            try await model.backend.setFavorites(favorites)
                            onSaved()
                            dismiss()
                        }
                    }
                    .bold()
                }
            }
            .sheet(isPresented: $picking) {
                DramaPickerSheet { s in if !favorites.contains(where: { $0.showId == s.showId }) && favorites.count < 4 { favorites.append(s) } }
            }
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
