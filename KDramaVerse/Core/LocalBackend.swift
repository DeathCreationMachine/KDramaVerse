import Foundation

/// On-device demo backend used when Supabase isn't configured (and for UI tests).
/// Same behavior as the live backend, minus other real users: community content is seeded sample data.
actor LocalBackend: Backend {
    nonisolated var isLive: Bool { false }

    struct State: Codable, Sendable {
        var signedIn = false
        var me: Profile?
        var library: [LibraryItem] = []
        var lists: [CustomList] = []
        var progress: [EpisodeProgress] = []
        var logs: [LogEntry] = []
        var ratings: [RatingRow] = []
        var follows: [FollowRow] = []
        var comments: [Comment] = []
        var activities: [ActivityItem] = []
        var favorites: [UUID: [DramaSnapshot]] = [:]
        var watchlists: [UUID: [DramaSnapshot]] = [:]
        var boards: [Board] = []
        var threads: [ForumThread] = []
        var posts: [Post] = []
        var likes: Set<String> = []
        var blocked: Set<UUID> = []
        var acceptedTerms: Int?
        var people: [PublicProfile] = []
        var reports: Int = 0
    }

    struct RatingRow: Codable, Sendable, Hashable {
        var userId: UUID
        var snapshot: DramaSnapshot
        var rating: Int?
        var liked: Bool
        var updatedAt: Date
    }

    struct FollowRow: Codable, Sendable, Hashable {
        var follower: UUID
        var followee: UUID
        var createdAt: Date
    }

    private var state: State
    private let storeURL: URL?

    /// - Parameters:
    ///   - storeURL: where to persist (nil = memory only).
    ///   - scenario: seeds a signed-in demo user with library, progress and reviews (screenshots).
    init(storeURL: URL?, demoUser: Bool, plus: Bool = false) {
        self.storeURL = storeURL
        if let storeURL, let data = try? Data(contentsOf: storeURL),
           let saved = try? LocalBackend.decoder.decode(State.self, from: data) {
            state = saved
        } else {
            state = LocalBackend.seed(demoUser: demoUser, plus: plus)
        }
    }

    static let encoder: JSONEncoder = { let e = JSONEncoder(); e.dateEncodingStrategy = .iso8601; return e }()
    static let decoder: JSONDecoder = { let d = JSONDecoder(); d.dateDecodingStrategy = .iso8601; return d }()

    private func save() {
        guard let storeURL else { return }
        try? FileManager.default.createDirectory(at: storeURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? LocalBackend.encoder.encode(state).write(to: storeURL, options: .atomic)
    }

    private func me() throws -> Profile {
        guard state.signedIn, let me = state.me else { throw BackendError.notSignedIn }
        return me
    }

    // MARK: Auth

    func restoreSession() async -> UUID? { state.signedIn ? state.me?.id : nil }

    private func signInLocal(name: String) -> UUID {
        if state.me == nil {
            state.me = Profile(id: UUID(), username: name, bio: "", avatarURL: nil, avatarIsGIF: false, aura: .none,
                               nameColor: .standard, isPlus: false, badges: [], notifyNewEpisodes: true, createdAt: Date())
        }
        state.signedIn = true
        save()
        return state.me!.id
    }

    func signInWithApple(idToken: String, nonce: String) async throws -> UUID { signInLocal(name: "dramafan\(Int.random(in: 100...999))") }

    func signIn(email: String, password: String) async throws -> UUID {
        guard email.contains("@"), password.count >= 6 else { throw BackendError.invalidInput("Enter a valid email and a password of at least 6 characters.") }
        let base = email.split(separator: "@").first.map(String.init) ?? "dramafan"
        return signInLocal(name: String(base.filter { $0.isLetter || $0.isNumber }.prefix(16)).lowercased())
    }

    func signUp(email: String, password: String) async throws -> UUID { try await signIn(email: email, password: password) }

    func signOut() async throws { state.signedIn = false; save() }

    func deleteAccount() async throws {
        let id = try me().id
        state.threads.removeAll { $0.authorId == id }
        state.posts.removeAll { $0.authorId == id }
        let fresh = LocalBackend.seed(demoUser: false, plus: false)
        var next = fresh
        next.threads = state.threads
        next.posts = state.posts
        state = next
        save()
    }

    // MARK: Profile

    func myProfile() async throws -> Profile { try me() }

    func updateProfile(_ update: ProfileUpdate) async throws -> Profile {
        var p = try me()
        if let u = update.username {
            guard LocalBackend.validUsername(u) else { throw BackendError.invalidInput("Usernames are 3–20 letters, numbers, _ or . and must be clean.") }
            p.username = u
        }
        if let b = update.bio {
            if ProfanityFilter.shared.containsProfanity(b) { throw BackendError.profanity }
            p.bio = String(b.prefix(160))
        }
        if let c = update.nameColor {
            if c.isPremium && !p.isPlus { throw BackendError.plusRequired }
            p.nameColor = c
        }
        if let a = update.aura {
            if a.isPremium && !p.isPlus { throw BackendError.plusRequired }
            p.aura = a
        }
        if let n = update.notifyNewEpisodes { p.notifyNewEpisodes = n }
        state.me = p
        save()
        return p
    }

    func uploadAvatar(_ data: Data, isGIF: Bool) async throws -> Profile {
        var p = try me()
        if isGIF && !p.isPlus { throw BackendError.plusRequired }
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("avatars", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let file = dir.appendingPathComponent("\(UUID().uuidString).\(isGIF ? "gif" : "jpg")")
        try data.write(to: file)
        p.avatarURL = file.absoluteString
        p.avatarIsGIF = isGIF
        state.me = p
        save()
        return p
    }

    func removeAvatar() async throws -> Profile {
        var p = try me()
        p.avatarURL = nil
        p.avatarIsGIF = false
        state.me = p
        save()
        return p
    }

    func profile(id: UUID) async throws -> PublicProfile? {
        if state.me?.id == id { return state.me?.publicProfile }
        return state.people.first { $0.id == id }
    }

    /// Demo mode mirrors the device's StoreKit state (there's no server to verify with).
    func syncPlus(originalTransactionId: UInt64?) async throws {
        guard var p = state.me else { return }
        p.isPlus = originalTransactionId != nil
        if !p.isPlus {
            if p.nameColor.isPremium { p.nameColor = .standard }
            if p.aura.isPremium { p.aura = .none }
            if p.avatarIsGIF { p.avatarURL = nil; p.avatarIsGIF = false }
        }
        state.me = p
        save()
    }

    // MARK: Library

    func library() async throws -> [LibraryItem] { _ = try me(); return state.library.sorted { $0.updatedAt > $1.updatedAt } }

    func setStatus(_ status: WatchStatus?, for snapshot: DramaSnapshot) async throws {
        _ = try me()
        state.library.removeAll { $0.showId == snapshot.showId }
        if let status { state.library.append(LibraryItem(showId: snapshot.showId, status: status, snapshot: snapshot, updatedAt: Date())) }
        save()
    }

    // MARK: Progress

    func progress() async throws -> [EpisodeProgress] { _ = try me(); return state.progress }

    func setWatched(showId: Int, season: Int, episodes: [Int], runtime: Int, watched: Bool) async throws {
        _ = try me()
        state.progress.removeAll { $0.showId == showId && $0.seasonNumber == season && episodes.contains($0.episodeNumber) }
        if watched {
            state.progress += episodes.map { EpisodeProgress(showId: showId, seasonNumber: season, episodeNumber: $0, runtimeMinutes: runtime, watchedAt: Date()) }
        }
        save()
    }

    // MARK: Helpers

    private func profileOf(_ id: UUID) -> PublicProfile? {
        id == state.me?.id ? state.me?.publicProfile : state.people.first { $0.id == id }
    }
    private var myId: UUID? { state.signedIn ? state.me?.id : nil }
    private var followingIds: Set<UUID> {
        guard let me = myId else { return [] }
        return Set(state.follows.filter { $0.follower == me }.map(\.followee))
    }
    private func visible(_ user: UUID) -> Bool { !state.blocked.contains(user) }

    private func decorate(_ l: LogEntry) -> LogEntry {
        var l = l
        l.author = profileOf(l.userId)
        l.likedByMe = state.likes.contains("log:\(l.id)")
        l.commentCount = state.comments.filter { $0.targetType == .log && $0.targetId == l.id && visible($0.authorId) }.count
        return l
    }

    private func decorate(_ l: CustomList) -> CustomList {
        var l = l
        l.owner = profileOf(l.ownerId)
        l.likedByMe = state.likes.contains("list:\(l.id)")
        l.commentCount = state.comments.filter { $0.targetType == .list && $0.targetId == l.id && visible($0.authorId) }.count
        return l
    }

    private func record(_ kind: ActivityKind, subject: UUID? = nil, snapshot: DramaSnapshot? = nil, rating: Int? = nil,
                        target: UUID? = nil, title: String? = nil) {
        guard let me = myId else { return }
        state.activities.append(ActivityItem(id: UUID(), actorId: me, kind: kind, subjectUserId: subject, showId: snapshot?.showId,
                                             showName: snapshot?.name, posterPath: snapshot?.posterPath, rating: rating,
                                             targetId: target, targetTitle: title, createdAt: Date()))
    }

    func watchlist(userId: UUID) async throws -> [DramaSnapshot] {
        if userId == myId { return state.library.filter { $0.status == .planToWatch }.sorted { $0.updatedAt > $1.updatedAt }.map(\.snapshot) }
        return state.watchlists[userId] ?? []
    }

    // MARK: Lists

    func lists(ownerId: UUID?) async throws -> [CustomList] {
        let owner = try ownerId ?? me().id
        return state.lists.filter { $0.ownerId == owner && ($0.isPublic || owner == myId) }
            .sorted { $0.createdAt > $1.createdAt }.map(decorate)
    }

    func list(id: UUID) async throws -> CustomList? {
        state.lists.first { $0.id == id && ($0.isPublic || $0.ownerId == myId) && visible($0.ownerId) }.map(decorate)
    }

    func popularLists(showId: Int?) async throws -> [CustomList] {
        state.lists.filter { $0.isPublic && visible($0.ownerId) && (showId == nil || $0.entries.contains { $0.snapshot.showId == showId }) }
            .sorted { $0.likeCount == $1.likeCount ? $0.createdAt > $1.createdAt : $0.likeCount > $1.likeCount }.map(decorate)
    }

    func saveList(_ draft: ListDraft) async throws -> CustomList {
        let me = try me().id
        let name = draft.name.trimmingCharacters(in: .whitespaces)
        guard (1...60).contains(name.count) else { throw BackendError.invalidInput("List names are 1–60 characters.") }
        if ProfanityFilter.shared.containsProfanity(name) { throw BackendError.profanity }
        if !draft.description.isEmpty { try validatePost(draft.description) }
        for e in draft.entries where !e.note.isEmpty { try validatePost(e.note) }
        let entries = draft.entries.enumerated().map { ListEntry(snapshot: $0.element.snapshot, position: $0.offset + 1, note: $0.element.note) }
        if let id = draft.id, let i = state.lists.firstIndex(where: { $0.id == id && $0.ownerId == me }) {
            state.lists[i].name = name
            state.lists[i].emoji = draft.emoji
            state.lists[i].description = draft.description
            state.lists[i].ranked = draft.ranked
            state.lists[i].isPublic = draft.isPublic
            state.lists[i].entries = entries
            save()
            return decorate(state.lists[i])
        }
        let list = CustomList(id: UUID(), ownerId: me, name: name, emoji: draft.emoji, description: draft.description, ranked: draft.ranked,
                              isPublic: draft.isPublic, entries: entries, createdAt: Date())
        state.lists.append(list)
        if list.isPublic { record(.createdList, target: list.id, title: name) }
        save()
        return decorate(list)
    }

    func deleteList(id: UUID) async throws {
        let me = try me().id
        state.lists.removeAll { $0.id == id && $0.ownerId == me }
        state.comments.removeAll { $0.targetType == .list && $0.targetId == id }
        save()
    }

    func addToList(id: UUID, snapshot: DramaSnapshot) async throws {
        let me = try me().id
        guard let i = state.lists.firstIndex(where: { $0.id == id && $0.ownerId == me }) else { return }
        if !state.lists[i].entries.contains(where: { $0.snapshot.showId == snapshot.showId }) {
            let next = (state.lists[i].entries.map(\.position).max() ?? 0) + 1
            state.lists[i].entries.append(ListEntry(snapshot: snapshot, position: next, note: ""))
        }
        save()
    }

    func removeFromList(id: UUID, showId: Int) async throws {
        let me = try me().id
        guard let i = state.lists.firstIndex(where: { $0.id == id && $0.ownerId == me }) else { return }
        state.lists[i].entries.removeAll { $0.snapshot.showId == showId }
        save()
    }

    // MARK: Diary & reviews

    func saveLog(_ draft: LogDraft) async throws -> LogEntry {
        let me = try me().id
        if let r = draft.rating, !(1...10).contains(r) { throw BackendError.invalidInput("Ratings go from ½ to 5 stars.") }
        let review = draft.review.trimmingCharacters(in: .whitespacesAndNewlines)
        if !review.isEmpty { try validatePost(review) }
        let tags = try LocalBackend.validateTags(draft.tags)
        guard draft.watchedOn <= Date().addingTimeInterval(86_400) else { throw BackendError.invalidInput("The watch date can't be in the future.") }
        var entry = LogEntry(id: draft.id ?? UUID(), userId: me, showId: draft.snapshot.showId, showName: draft.snapshot.name,
                             posterPath: draft.snapshot.posterPath, seasonNumber: draft.episodeNumber == nil ? nil : (draft.seasonNumber ?? 1),
                             episodeNumber: draft.episodeNumber, watchedOn: draft.watchedOn, rating: draft.rating, liked: draft.liked,
                             rewatch: draft.rewatch, review: review, containsSpoilers: draft.containsSpoilers, tags: tags, createdAt: Date())
        if let i = state.logs.firstIndex(where: { $0.id == entry.id && $0.userId == me }) {
            entry.createdAt = state.logs[i].createdAt
            entry.likeCount = state.logs[i].likeCount
            state.logs[i] = entry
        } else {
            state.logs.append(entry)
            record(entry.hasReview ? .reviewed : .logged, snapshot: draft.snapshot, rating: entry.rating, target: entry.id,
                   title: entry.scopeLabel)
        }
        // A whole-series log also sets the member's rating/like for the drama (like the reference app).
        if entry.episodeNumber == nil {
            upsertRating(me, draft.snapshot, rating: draft.rating ?? currentRating(me, draft.snapshot.showId), liked: draft.liked || currentLiked(me, draft.snapshot.showId))
        } else if draft.liked {
            upsertRating(me, draft.snapshot, rating: currentRating(me, draft.snapshot.showId), liked: true)
        }
        if entry.episodeNumber == nil, !state.library.contains(where: { $0.showId == draft.snapshot.showId && $0.status == .completed }) {
            state.library.removeAll { $0.showId == draft.snapshot.showId }
            state.library.append(LibraryItem(showId: draft.snapshot.showId, status: .completed, snapshot: draft.snapshot, updatedAt: Date()))
        }
        save()
        return decorate(entry)
    }

    private func currentRating(_ user: UUID, _ show: Int) -> Int? { state.ratings.first { $0.userId == user && $0.snapshot.showId == show }?.rating }
    private func currentLiked(_ user: UUID, _ show: Int) -> Bool { state.ratings.first { $0.userId == user && $0.snapshot.showId == show }?.liked ?? false }
    private func upsertRating(_ user: UUID, _ snap: DramaSnapshot, rating: Int?, liked: Bool) {
        state.ratings.removeAll { $0.userId == user && $0.snapshot.showId == snap.showId }
        if rating != nil || liked { state.ratings.append(RatingRow(userId: user, snapshot: snap, rating: rating, liked: liked, updatedAt: Date())) }
    }

    func deleteLog(id: UUID) async throws {
        let me = try me().id
        state.logs.removeAll { $0.id == id && $0.userId == me }
        state.comments.removeAll { $0.targetType == .log && $0.targetId == id }
        state.activities.removeAll { $0.targetId == id }
        save()
    }

    func diary(userId: UUID?) async throws -> [LogEntry] {
        let user = try userId ?? me().id
        guard visible(user) else { return [] }
        return state.logs.filter { $0.userId == user }
            .sorted { $0.watchedOn == $1.watchedOn ? $0.createdAt > $1.createdAt : $0.watchedOn > $1.watchedOn }.map(decorate)
    }

    func log(id: UUID) async throws -> LogEntry? { state.logs.first { $0.id == id && visible($0.userId) }.map(decorate) }

    func popularReviews(showId: Int?) async throws -> [LogEntry] {
        let weekAgo = Date().addingTimeInterval(-7 * 86_400 * 4)
        return state.logs.filter { $0.hasReview && visible($0.userId) && (showId == nil ? $0.createdAt > weekAgo : $0.showId == showId) }
            .sorted { $0.likeCount == $1.likeCount ? $0.createdAt > $1.createdAt : $0.likeCount > $1.likeCount }.map(decorate)
    }

    func friendsReviews(showId: Int) async throws -> [LogEntry] {
        let f = followingIds
        return state.logs.filter { $0.showId == showId && f.contains($0.userId) && visible($0.userId) }
            .sorted { $0.watchedOn > $1.watchedOn }.map(decorate)
    }

    func myRating(showId: Int) async throws -> DramaRating? {
        guard let me = myId, let r = state.ratings.first(where: { $0.userId == me && $0.snapshot.showId == showId }) else { return nil }
        return DramaRating(showId: showId, rating: r.rating, liked: r.liked)
    }

    func setRating(_ snapshot: DramaSnapshot, rating: Int?, liked: Bool) async throws {
        let me = try me().id
        if let r = rating, !(1...10).contains(r) { throw BackendError.invalidInput("Ratings go from ½ to 5 stars.") }
        let wasLiked = currentLiked(me, snapshot.showId)
        upsertRating(me, snapshot, rating: rating, liked: liked)
        if liked && !wasLiked { record(.likedShow, snapshot: snapshot) }
        save()
    }

    func histogram(showId: Int) async throws -> RatingHistogram {
        var h = RatingHistogram.empty
        for r in state.ratings where r.snapshot.showId == showId {
            if let v = r.rating { h.counts[v - 1] += 1 }
            if r.liked { h.likes += 1 }
        }
        h.watched = Set(state.logs.filter { $0.showId == showId }.map(\.userId)).union(state.ratings.filter { $0.snapshot.showId == showId }.map(\.userId)).count
        return h
    }

    func likedDramas(userId: UUID) async throws -> [DramaSnapshot] {
        state.ratings.filter { $0.userId == userId && $0.liked }.sorted { $0.updatedAt > $1.updatedAt }.map(\.snapshot)
    }

    func likedReviews(userId: UUID) async throws -> [LogEntry] {
        guard userId == myId else { return [] }   // demo: only the signed-in member's likes are tracked
        return state.logs.filter { state.likes.contains("log:\($0.id)") && visible($0.userId) }.map(decorate)
    }

    func likedLists(userId: UUID) async throws -> [CustomList] {
        guard userId == myId else { return [] }
        return state.lists.filter { $0.isPublic && state.likes.contains("list:\($0.id)") }.map(decorate)
    }

    // MARK: Social graph

    func member(userId: UUID) async throws -> MemberSummary {
        guard let p = profileOf(userId) else { throw BackendError.server("Member not found.") }
        let year = Calendar(identifier: .gregorian).component(.year, from: Date())
        let logs = state.logs.filter { $0.userId == userId }
        let watched = Set(logs.map(\.showId)).union(userId == myId ? state.library.filter { $0.status == .completed }.map(\.showId) : [])
        let bio = userId == myId ? (state.me?.bio ?? "") : (LocalBackend.bios[p.username] ?? "")
        return MemberSummary(profile: p, bio: bio,
                             followers: state.follows.filter { $0.followee == userId }.count,
                             following: state.follows.filter { $0.follower == userId }.count,
                             isFollowing: followingIds.contains(userId),
                             dramasWatched: watched.count,
                             thisYear: Set(logs.filter { Calendar(identifier: .gregorian).component(.year, from: $0.watchedOn) == year }.map(\.showId)).count,
                             listCount: state.lists.filter { $0.ownerId == userId && ($0.isPublic || userId == myId) }.count,
                             favorites: state.favorites[userId] ?? [])
    }

    func setFollowing(userId: UUID, following: Bool) async throws {
        let me = try me().id
        guard userId != me else { throw BackendError.invalidInput("You can't follow yourself.") }
        let exists = state.follows.contains { $0.follower == me && $0.followee == userId }
        if following && !exists {
            state.follows.append(FollowRow(follower: me, followee: userId, createdAt: Date()))
            record(.followed, subject: userId)
        } else if !following {
            state.follows.removeAll { $0.follower == me && $0.followee == userId }
        }
        save()
    }

    func followers(userId: UUID) async throws -> [PublicProfile] {
        state.follows.filter { $0.followee == userId && visible($0.follower) }.compactMap { profileOf($0.follower) }
    }

    func following(userId: UUID) async throws -> [PublicProfile] {
        state.follows.filter { $0.follower == userId && visible($0.followee) }.compactMap { profileOf($0.followee) }
    }

    func searchMembers(_ query: String) async throws -> [PublicProfile] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return [] }
        return ([state.me?.publicProfile].compactMap { $0 } + state.people).filter { $0.username.lowercased().contains(q) && visible($0.id) }
    }

    func activity(_ scope: ActivityScope) async throws -> [ActivityItem] {
        let me = try me().id
        let f = followingIds
        let items = state.activities.filter { a in
            guard visible(a.actorId) else { return false }
            switch scope {
            case .friends: return f.contains(a.actorId)
            case .you: return a.actorId == me
            case .incoming: return a.actorId != me && (a.subjectUserId == me || self.ownsTarget(a, me))
            }
        }
        return items.sorted { $0.createdAt > $1.createdAt }.prefix(100).map { a in
            var a = a
            a.actor = profileOf(a.actorId)
            a.subject = a.subjectUserId.flatMap(profileOf)
            return a
        }
    }

    private func ownsTarget(_ a: ActivityItem, _ me: UUID) -> Bool {
        guard let t = a.targetId, [.likedLog, .likedList, .commented].contains(a.kind) else { return false }
        return state.logs.contains { $0.id == t && $0.userId == me } || state.lists.contains { $0.id == t && $0.ownerId == me }
    }

    func trendingWithFriends() async throws -> [TrendingDrama] {
        let f = followingIds
        let recent = state.logs.filter { f.contains($0.userId) && $0.watchedOn > Date().addingTimeInterval(-60 * 86_400) }
        var counts: [Int: (DramaSnapshot, Set<UUID>)] = [:]
        for l in recent {
            let snap = DramaSnapshot(showId: l.showId, name: l.showName, posterPath: l.posterPath, genres: [], totalEpisodes: 0, runtimeMinutes: 0, year: nil)
            var entry = counts[l.showId] ?? (snap, [])
            entry.1.insert(l.userId)
            counts[l.showId] = entry
        }
        return counts.values.map { TrendingDrama(snapshot: $0.0, friends: $0.1.count) }
            .sorted { $0.friends == $1.friends ? $0.snapshot.name < $1.snapshot.name : $0.friends > $1.friends }
    }

    func setFavorites(_ favorites: [DramaSnapshot]) async throws {
        let me = try me().id
        guard favorites.count <= 4 else { throw BackendError.invalidInput("Pick up to 4 favorites.") }
        state.favorites[me] = favorites
        save()
    }

    func comments(target: CommentTarget, id: UUID) async throws -> [Comment] {
        state.comments.filter { $0.targetType == target && $0.targetId == id && visible($0.authorId) }
            .sorted { $0.createdAt < $1.createdAt }
            .map { c in var c = c; c.author = profileOf(c.authorId); return c }
    }

    func addComment(target: CommentTarget, id: UUID, body: String) async throws -> Comment {
        let me = try me()
        try requireTerms()
        try validatePost(body)
        var c = Comment(id: UUID(), targetType: target, targetId: id, authorId: me.id, body: body.trimmingCharacters(in: .whitespacesAndNewlines), createdAt: Date())
        state.comments.append(c)
        let owner = target == .log ? state.logs.first { $0.id == id }?.userId : state.lists.first { $0.id == id }?.ownerId
        let title = target == .log ? state.logs.first { $0.id == id }?.showName : state.lists.first { $0.id == id }?.name
        record(.commented, subject: owner, target: id, title: title)
        save()
        c.author = me.publicProfile
        return c
    }

    // MARK: Community

    func boards() async throws -> [Board] { state.boards.sorted { $0.sort < $1.sort } }

    private func decorate(_ t: ForumThread) -> ForumThread {
        var t = t
        t.author = t.authorId == state.me?.id ? state.me?.publicProfile : state.people.first { $0.id == t.authorId }
        t.likedByMe = state.likes.contains("thread:\(t.id)")
        t.replyCount = state.posts.filter { $0.threadId == t.id && !state.blocked.contains($0.authorId) }.count
        return t
    }

    func threads(boardId: String?, showId: Int?) async throws -> [ForumThread] {
        state.threads
            .filter { (boardId == nil || $0.boardId == boardId) && (showId == nil || $0.showId == showId) && !state.blocked.contains($0.authorId) }
            .sorted { $0.createdAt > $1.createdAt }.map(decorate)
    }

    private func requireTerms() throws {
        guard let v = state.acceptedTerms, v >= Legal.termsVersion else { throw BackendError.termsNotAccepted }
    }

    func createThread(boardId: String, showId: Int?, showName: String?, title: String, body: String) async throws -> ForumThread {
        let id = try me().id
        try requireTerms()
        try validatePost(title, min: 3)
        try validatePost(body)
        let t = ForumThread(id: UUID(), boardId: boardId, showId: showId, showName: showName, authorId: id,
                            title: String(title.prefix(120)), body: body, createdAt: Date(), replyCount: 0, likeCount: 0, likedByMe: false)
        state.threads.append(t)
        save()
        return decorate(t)
    }

    func posts(threadId: UUID) async throws -> [Post] {
        state.posts.filter { $0.threadId == threadId && !state.blocked.contains($0.authorId) }
            .sorted { $0.createdAt < $1.createdAt }
            .map { p in
                var p = p
                p.author = p.authorId == state.me?.id ? state.me?.publicProfile : state.people.first { $0.id == p.authorId }
                p.likedByMe = state.likes.contains("post:\(p.id)")
                return p
            }
    }

    func reply(threadId: UUID, parentPostId: UUID?, body: String) async throws -> Post {
        let me = try me()
        try requireTerms()
        try validatePost(body)
        var p = Post(id: UUID(), threadId: threadId, authorId: me.id, parentPostId: parentPostId, body: body, createdAt: Date(), likeCount: 0, likedByMe: false)
        state.posts.append(p)
        save()
        p.author = me.publicProfile
        return p
    }

    func setLike(target: ReportTarget, id: UUID, liked: Bool) async throws {
        _ = try me()
        let key = "\(target.rawValue):\(id)"
        guard liked != state.likes.contains(key) else { return }
        if liked { state.likes.insert(key) } else { state.likes.remove(key) }
        let delta = liked ? 1 : -1
        if target == .thread, let i = state.threads.firstIndex(where: { $0.id == id }) { state.threads[i].likeCount += delta }
        if target == .post, let i = state.posts.firstIndex(where: { $0.id == id }) { state.posts[i].likeCount += delta }
        if target == .log, let i = state.logs.firstIndex(where: { $0.id == id }) {
            state.logs[i].likeCount += delta
            if liked { record(.likedLog, subject: state.logs[i].userId, target: id, title: state.logs[i].showName) }
        }
        if target == .list, let i = state.lists.firstIndex(where: { $0.id == id }) {
            state.lists[i].likeCount += delta
            if liked { record(.likedList, subject: state.lists[i].ownerId, target: id, title: state.lists[i].name) }
        }
        save()
    }

    func deleteOwn(target: ReportTarget, id: UUID) async throws {
        let me = try me().id
        switch target {
        case .thread: state.threads.removeAll { $0.id == id && $0.authorId == me }; state.posts.removeAll { $0.threadId == id }
        case .post: state.posts.removeAll { $0.id == id && $0.authorId == me }
        case .log: state.logs.removeAll { $0.id == id && $0.userId == me }
        case .list: state.lists.removeAll { $0.id == id && $0.ownerId == me }
        case .comment: state.comments.removeAll { $0.id == id && $0.authorId == me }
        case .user: break
        }
        save()
    }

    func report(target: ReportTarget, id: UUID, reason: ReportReason, note: String?) async throws {
        _ = try me()
        state.reports += 1   // the live backend writes to `reports` and the moderation queue
        save()
    }

    func block(userId: UUID) async throws { _ = try me(); state.blocked.insert(userId); save() }
    func unblock(userId: UUID) async throws { _ = try me(); state.blocked.remove(userId); save() }
    func blockedUsers() async throws -> [PublicProfile] { state.people.filter { state.blocked.contains($0.id) } }

    func hasAcceptedTerms(version: Int) async throws -> Bool { (state.acceptedTerms ?? 0) >= version }
    func acceptTerms(version: Int) async throws { _ = try me(); state.acceptedTerms = version; save() }

    func registerDevice(token: String, sandbox: Bool) async throws {}
}

// MARK: - Demo seed

extension LocalBackend {
    static let defaultBoards: [Board] = [
        Board(id: "general", title: "General Chat", subtitle: "Anything K-drama", symbol: "bubble.left.and.bubble.right.fill", sort: 1),
        Board(id: "recommendations", title: "Recommendations", subtitle: "What should I watch next?", symbol: "sparkles.tv.fill", sort: 2),
        Board(id: "ost", title: "OST & Music", subtitle: "Soundtracks on repeat", symbol: "music.note", sort: 3),
        Board(id: "news", title: "Casting & News", subtitle: "Upcoming dramas and casting talk", symbol: "newspaper.fill", sort: 4),
        Board(id: "drama", title: "Drama Threads", subtitle: "Episode discussions for each show", symbol: "film.stack.fill", sort: 5),
    ]

    static func seed(demoUser: Bool, plus: Bool) -> State {
        var s = State()
        s.boards = defaultBoards
        func person(_ n: Int, _ name: String, _ color: NameColor, _ aura: AvatarAura, _ plus: Bool, _ badges: [String]) -> PublicProfile {
            PublicProfile(id: UUID(uuidString: "00000000-0000-0000-0000-00000000000\(n)")!, username: name, avatarURL: nil, avatarIsGIF: false,
                          aura: aura, nameColor: color, isPlus: plus, badges: badges)
        }
        s.people = [
            person(1, "moonlit_mina", .lavender, .moonlight, true, ["plus_member", "critic"]),
            person(2, "seoulsearcher", .standard, .none, false, ["first_review"]),
            person(3, "kimchi_and_chill", .gold, .petals, true, ["golden_hanbok", "marathoner"]),
            person(4, "ost_obsessed", .standard, .none, false, []),
            person(5, "hallyu_hana", .sky, .starfall, true, ["plus_member", "completionist"]),
            person(6, "palace_pundit", .standard, .none, false, ["critic"]),
        ]
        let now = Date()
        func ago(_ h: Double) -> Date { now.addingTimeInterval(-h * 3600) }
        let ids = (1...6).map { UUID(uuidString: "10000000-0000-0000-0000-00000000000\($0)")! }
        s.threads = [
            ForumThread(id: ids[0], boardId: "drama", showId: 900001, showName: "Spring Letters", authorId: s.people[0].id,
                        title: "Episode 8 ending — who wrote the last letter?", body: "I paused for five minutes after that final scene. My theory: the bookshop owner's daughter has been replying all along. Thoughts?",
                        createdAt: ago(3), replyCount: 0, likeCount: 42, likedByMe: false),
            ForumThread(id: ids[1], boardId: "recommendations", showId: nil, showName: nil, authorId: s.people[1].id,
                        title: "Cozy dramas for a rainy weekend?", body: "Just finished a heavy thriller and need something warm. Small-town settings are a plus!",
                        createdAt: ago(9), replyCount: 0, likeCount: 18, likedByMe: false),
            ForumThread(id: ids[2], boardId: "ost", showId: nil, showName: nil, authorId: s.people[3].id,
                        title: "Rooftop Melody's soundtrack is unreal", body: "The piano theme from episode 3 has been stuck in my head for a week.",
                        createdAt: ago(20), replyCount: 0, likeCount: 27, likedByMe: false),
            ForumThread(id: ids[3], boardId: "general", showId: nil, showName: nil, authorId: s.people[2].id,
                        title: "What got you into K-dramas?", body: "Mine was a late-night channel surf. Share your first drama!",
                        createdAt: ago(30), replyCount: 0, likeCount: 64, likedByMe: false),
            ForumThread(id: ids[4], boardId: "drama", showId: 900003, showName: "Crimson Umbrella", authorId: s.people[2].id,
                        title: "The weather pattern clue (spoiler-free)", body: "Anyone else tracking the forecasts shown on screen? I think they predict the next scene.",
                        createdAt: ago(40), replyCount: 0, likeCount: 31, likedByMe: false),
            ForumThread(id: ids[5], boardId: "news", showId: nil, showName: nil, authorId: s.people[0].id,
                        title: "Hoping for a Palace Archivist season 2", body: "That ending left so many doors open.",
                        createdAt: ago(60), replyCount: 0, likeCount: 12, likedByMe: false),
        ]
        func post(_ t: Int, _ who: Int, _ body: String, _ h: Double, _ likes: Int) -> Post {
            Post(id: UUID(), threadId: ids[t], authorId: s.people[who].id, parentPostId: nil, body: body, createdAt: ago(h), likeCount: likes, likedByMe: false)
        }
        s.posts = [
            post(0, 2, "100% the daughter. The handwriting on the envelope in episode 2 matches!", 2.5, 15),
            post(0, 1, "I think it's the postal worker's own mother. That flashback with the stamp collection was not random.", 2, 9),
            post(0, 3, "The music cue when the letter arrives is the same as the mother's theme… just saying.", 1, 21),
            post(1, 2, "Hanok Hotel! Three siblings, one guesthouse, all the feelings.", 8, 7),
            post(1, 0, "Jeju Night Market is pure comfort food in drama form.", 7, 5),
            post(3, 1, "A friend made me watch a palace drama and I never looked back.", 25, 11),
        ]
        let mock = MockDramaService.seeds
        func snap(_ show: Int) -> DramaSnapshot { MockDramaService.detail(mock.first { $0.id == show }!).snapshot }
        func day(_ d: Double) -> Date { now.addingTimeInterval(-d * 86_400) }

        // Other members' diaries (whole-series and episode logs) with reviews, likes and tags.
        struct L { let who: Int, show: Int, r: Int?, liked: Bool, text: String, d: Double, likes: Int, ep: Int?, tags: [String], spoil: Bool, rewatch: Bool }
        let others: [L] = [
            L(who: 0, show: 900001, r: 9, liked: true, text: "Gentle, beautifully shot and the letters had me in tears. A slow burn that pays off.", d: 1, likes: 48, ep: nil, tags: ["slow burn", "healing"], spoil: false, rewatch: false),
            L(who: 2, show: 900001, r: 8, liked: false, text: "Lovely chemistry between the leads. The middle episodes drag a little.", d: 2, likes: 12, ep: nil, tags: ["romance"], spoil: false, rewatch: false),
            L(who: 1, show: 900002, r: 10, liked: true, text: "Clever mystery with a royal court twist. Every episode ends on a hook.", d: 3, likes: 61, ep: nil, tags: ["sageuk", "mystery"], spoil: false, rewatch: true),
            L(who: 3, show: 900003, r: 8, liked: true, text: "Atmospheric and tense. The rain scenes are gorgeous.", d: 4, likes: 23, ep: nil, tags: ["thriller"], spoil: false, rewatch: false),
            L(who: 0, show: 900003, r: 7, liked: false, text: "The umbrella turns out to belong to the forecaster's late father. I did not see it coming.", d: 5, likes: 9, ep: 6, tags: [], spoil: true, rewatch: false),
            L(who: 4, show: 900005, r: 9, liked: true, text: "Comfort food in drama form. I want a tangerine stall now.", d: 1.5, likes: 34, ep: nil, tags: ["healing", "food"], spoil: false, rewatch: false),
            L(who: 5, show: 900002, r: 9, liked: true, text: "The archive scenes are shot like a heist movie. Superb.", d: 6, likes: 27, ep: nil, tags: ["sageuk"], spoil: false, rewatch: false),
            L(who: 5, show: 900010, r: 10, liked: true, text: "Two fifty-somethings opening a flower shop is the most romantic thing I've seen all year.", d: 8, likes: 40, ep: nil, tags: ["healing", "second chance"], spoil: false, rewatch: false),
            L(who: 2, show: 900005, r: 8, liked: true, text: "", d: 2.5, likes: 0, ep: 7, tags: [], spoil: false, rewatch: false),
            L(who: 1, show: 900008, r: 7, liked: false, text: "Cute songs, thin plot. Still finished it in two nights.", d: 9, likes: 6, ep: nil, tags: ["music"], spoil: false, rewatch: false),
            L(who: 0, show: 900011, r: 8, liked: true, text: "", d: 0.5, likes: 0, ep: 8, tags: [], spoil: false, rewatch: false),
            L(who: 3, show: 900006, r: 9, liked: true, text: "An action drama where the hero's biggest threat is a juice box spill. Perfect.", d: 12, likes: 31, ep: nil, tags: ["action", "comedy"], spoil: false, rewatch: false),
            L(who: 2, show: 900004, r: 6, liked: false, text: "Great premise, too many flashbacks.", d: 20, likes: 4, ep: nil, tags: [], spoil: false, rewatch: false),
            L(who: 4, show: 900009, r: 8, liked: false, text: "The ghost steals every scene she's in.", d: 15, likes: 18, ep: nil, tags: ["fantasy"], spoil: false, rewatch: false),
            L(who: 5, show: 900001, r: 10, liked: true, text: "Every episode feels like a hand-written letter.", d: 0.8, likes: 22, ep: nil, tags: ["healing"], spoil: false, rewatch: false),
        ]
        for l in others {
            let sn = snap(l.show)
            let entry = LogEntry(id: UUID(), userId: s.people[l.who].id, showId: l.show, showName: sn.name, posterPath: nil,
                                 seasonNumber: l.ep == nil ? nil : 1, episodeNumber: l.ep, watchedOn: day(l.d), rating: l.r, liked: l.liked,
                                 rewatch: l.rewatch, review: l.text, containsSpoilers: l.spoil, tags: l.tags, createdAt: day(l.d), likeCount: l.likes)
            s.logs.append(entry)
            if l.ep == nil || l.liked {
                s.ratings.removeAll { $0.userId == entry.userId && $0.snapshot.showId == l.show }
                s.ratings.append(RatingRow(userId: entry.userId, snapshot: sn, rating: l.ep == nil ? l.r : nil, liked: l.liked, updatedAt: day(l.d)))
            }
            s.activities.append(ActivityItem(id: UUID(), actorId: entry.userId, kind: entry.hasReview ? .reviewed : .logged, subjectUserId: nil,
                                             showId: l.show, showName: sn.name, posterPath: nil, rating: l.r, targetId: entry.id,
                                             targetTitle: entry.scopeLabel, createdAt: day(l.d)))
        }
        // Extra ratings so drama histograms look like a real community.
        let crowd: [(Int, [Int])] = [(900001, [10, 9, 9, 8, 8, 8, 7, 10, 9, 6]), (900002, [10, 10, 9, 9, 9, 8, 10]), (900003, [8, 7, 9, 6, 8, 8]),
                                     (900005, [8, 7, 9, 7]), (900010, [9, 10, 8]), (900004, [7, 6, 8, 5])]
        for (show, values) in crowd {
            for (i, v) in values.enumerated() {
                s.ratings.append(RatingRow(userId: UUID(), snapshot: snap(show), rating: v, liked: i % 3 == 0, updatedAt: day(Double(i + 10))))
            }
        }
        // Public lists.
        func entries(_ shows: [Int], _ notes: [String] = []) -> [ListEntry] {
            shows.enumerated().map { ListEntry(snapshot: snap($0.element), position: $0.offset + 1, note: $0.offset < notes.count ? notes[$0.offset] : "") }
        }
        let l1 = CustomList(id: UUID(), ownerId: s.people[0].id, name: "Dramas that feel like a warm blanket", emoji: "🧣",
                            description: "For the nights you need something kind.", ranked: false, isPublic: true,
                            entries: entries([900001, 900005, 900010, 900012], ["Letters, tears, healing.", "Tangerines!"]), createdAt: day(10), likeCount: 87)
        let l2 = CustomList(id: UUID(), ownerId: s.people[5].id, name: "Every palace drama, ranked", emoji: "👑",
                            description: "Strictly my opinion. Fight me in the comments.", ranked: true, isPublic: true,
                            entries: entries([900002, 900007, 900009], ["The new gold standard.", "Matchmaking meets court politics.", "Ghost + crown = yes."]), createdAt: day(14), likeCount: 132)
        let l3 = CustomList(id: UUID(), ownerId: s.people[2].id, name: "Binge in one weekend", emoji: "⚡️",
                            description: "12 episodes or fewer.", ranked: false, isPublic: true,
                            entries: entries([900003, 900006, 900009, 900008, 900012]), createdAt: day(20), likeCount: 45)
        s.lists = [l1, l2, l3]
        for l in s.lists {
            s.activities.append(ActivityItem(id: UUID(), actorId: l.ownerId, kind: .createdList, subjectUserId: nil, showId: nil, showName: nil,
                                             posterPath: nil, rating: nil, targetId: l.id, targetTitle: l.name, createdAt: l.createdAt))
        }
        // Comments on the most popular review and list.
        let topReview = s.logs[2]
        s.comments = [
            Comment(id: UUID(), targetType: .log, targetId: topReview.id, authorId: s.people[5].id, body: "Agreed, the episode 12 reveal is all-time.", createdAt: day(2.5)),
            Comment(id: UUID(), targetType: .log, targetId: topReview.id, authorId: s.people[3].id, body: "Adding this to my watchlist right now.", createdAt: day(2)),
            Comment(id: UUID(), targetType: .list, targetId: l2.id, authorId: s.people[1].id, body: "Palace Archivist at #1 is correct.", createdAt: day(12)),
        ]
        // Follow graph between sample members.
        let pairs = [(0, 1), (0, 2), (1, 0), (2, 0), (2, 5), (3, 0), (4, 0), (5, 0), (5, 1), (1, 5), (3, 2), (4, 5)]
        s.follows = pairs.map { FollowRow(follower: s.people[$0.0].id, followee: s.people[$0.1].id, createdAt: day(30)) }
        s.favorites[s.people[0].id] = [900001, 900010, 900005, 900002].map(snap)
        s.favorites[s.people[5].id] = [900002, 900010, 900007, 900001].map(snap)
        s.favorites[s.people[2].id] = [900006, 900003, 900009, 900005].map(snap)
        s.watchlists[s.people[0].id] = [900004, 900012].map(snap)
        s.watchlists[s.people[5].id] = [900008, 900011, 900003].map(snap)
        guard demoUser else { return s }

        let me = Profile(id: UUID(uuidString: "00000000-0000-0000-0000-0000000000AA")!, username: "drama_dreamer",
                         bio: "Romance & palace dramas. Always one more episode.", avatarURL: nil, avatarIsGIF: false,
                         aura: plus ? .petals : .none, nameColor: plus ? .rose : .standard, isPlus: plus,
                         badges: plus ? ["plus_member", "golden_hanbok", "first_review"] : ["first_review"],
                         notifyNewEpisodes: true, createdAt: ago(24 * 200))
        s.me = me
        s.signedIn = true
        s.acceptedTerms = Legal.termsVersion
        let statuses: [(Int, WatchStatus)] = [(0, .watching), (2, .watching), (4, .watching), (1, .completed), (3, .completed),
                                              (9, .completed), (6, .completed), (5, .planToWatch), (8, .planToWatch), (11, .dropped)]
        for (offset, (idx, status)) in statuses.enumerated() {
            let snap = MockDramaService.detail(mock[idx]).snapshot
            s.library.append(LibraryItem(showId: snap.showId, status: status, snapshot: snap, updatedAt: ago(Double(offset) * 6)))
        }
        // Progress spread over the year for the recap chart.
        let cal = Calendar(identifier: .gregorian)
        let year = cal.component(.year, from: now)
        var monthCursor = 1
        for (idx, status) in statuses where status != .planToWatch {
            let seed = mock[idx]
            let watchedCount = status == .completed ? seed.episodes : (status == .dropped ? 3 : seed.episodes / 2 - 1)
            for ep in 1...max(watchedCount, 1) {
                let month = min(monthCursor + ep / 6, cal.component(.month, from: now))
                let date = cal.date(from: DateComponents(year: year, month: month, day: min(1 + ep, 27), hour: 21)) ?? now
                s.progress.append(EpisodeProgress(showId: seed.id, seasonNumber: 1, episodeNumber: ep, runtimeMinutes: seed.runtime, watchedAt: min(date, now)))
            }
            monthCursor = monthCursor % 10 + 2
        }
        // My diary: whole-series logs spread across months + recent episode logs.
        struct M { let idx: Int, r: Int?, liked: Bool, text: String, d: Double, ep: Int?, tags: [String], rewatch: Bool, likes: Int }
        let mine: [M] = [
            M(idx: 4, r: 8, liked: true, text: "", d: 1, ep: 7, tags: [], rewatch: false, likes: 0),
            M(idx: 0, r: 9, liked: true, text: "Episode 8 wrecked me. The letter scene on the bridge!", d: 3, ep: 8, tags: ["crying"], rewatch: false, likes: 4),
            M(idx: 2, r: nil, liked: false, text: "", d: 6, ep: 6, tags: [], rewatch: false, likes: 0),
            M(idx: 1, r: 10, liked: true, text: "Best historical mystery I've seen in years. The archive set alone deserves an award.", d: 24, ep: nil, tags: ["sageuk", "mystery"], rewatch: false, likes: 15),
            M(idx: 3, r: 9, liked: false, text: "The finale wrapped every loop perfectly.", d: 55, ep: nil, tags: ["time loop"], rewatch: false, likes: 7),
            M(idx: 9, r: 8, liked: true, text: "Warm, funny and the flower shop scenes are gorgeous.", d: 90, ep: nil, tags: ["healing"], rewatch: false, likes: 5),
            M(idx: 6, r: 7, liked: false, text: "Charming but predictable.", d: 140, ep: nil, tags: ["romcom"], rewatch: false, likes: 1),
            M(idx: 1, r: 10, liked: true, text: "", d: 200, ep: nil, tags: [], rewatch: true, likes: 0),
            M(idx: 11, r: 5, liked: false, text: "Couldn't connect with the siblings, dropped at episode 3.", d: 250, ep: nil, tags: [], rewatch: false, likes: 0),
        ]
        var myTopReview: UUID?
        for m in mine {
            let sn = MockDramaService.detail(mock[m.idx]).snapshot
            let e = LogEntry(id: UUID(), userId: me.id, showId: sn.showId, showName: sn.name, posterPath: nil, seasonNumber: m.ep == nil ? nil : 1,
                             episodeNumber: m.ep, watchedOn: day(m.d), rating: m.r, liked: m.liked, rewatch: m.rewatch, review: m.text,
                             containsSpoilers: false, tags: m.tags, createdAt: day(m.d), likeCount: m.likes)
            if m.likes == 15 { myTopReview = e.id }
            s.logs.append(e)
            if m.ep == nil, !s.ratings.contains(where: { $0.userId == me.id && $0.snapshot.showId == sn.showId }) {
                s.ratings.append(RatingRow(userId: me.id, snapshot: sn, rating: m.r, liked: m.liked, updatedAt: day(m.d)))
            }
            s.activities.append(ActivityItem(id: UUID(), actorId: me.id, kind: e.hasReview ? .reviewed : .logged, subjectUserId: nil,
                                             showId: sn.showId, showName: sn.name, posterPath: nil, rating: m.r, targetId: e.id,
                                             targetTitle: e.scopeLabel, createdAt: day(m.d)))
        }
        s.ratings.append(RatingRow(userId: me.id, snapshot: snap(900001), rating: nil, liked: true, updatedAt: day(3)))
        s.lists.append(CustomList(id: UUID(), ownerId: me.id, name: "Rainy Day Comfort", emoji: "☔️", description: "Tea, blanket, one of these.",
                                  ranked: false, isPublic: true, entries: entries([900010, 900005, 900012], ["Start here.", "", "Bring tissues."]),
                                  createdAt: day(30), likeCount: 9))
        s.lists.append(CustomList(id: UUID(), ownerId: me.id, name: "Palace Intrigue, Ranked", emoji: "👑", description: "",
                                  ranked: true, isPublic: true, entries: entries([900002, 900007]), createdAt: day(40), likeCount: 3))
        s.favorites[me.id] = [900002, 900001, 900010, 900004].map(snap)
        for i in [0, 1, 2, 5] { s.follows.append(FollowRow(follower: me.id, followee: s.people[i].id, createdAt: day(60))) }
        for i in [0, 2, 3] { s.follows.append(FollowRow(follower: s.people[i].id, followee: me.id, createdAt: day(50))) }
        s.likes.insert("log:\(topReview.id)")
        s.likes.insert("list:\(l2.id)")
        if let r = myTopReview {
            s.comments.append(Comment(id: UUID(), targetType: .log, targetId: r, authorId: s.people[0].id, body: "The archive set! Yes!", createdAt: day(20)))
            s.activities.append(ActivityItem(id: UUID(), actorId: s.people[0].id, kind: .likedLog, subjectUserId: me.id, showId: 900002,
                                             showName: "The Palace Archivist", posterPath: nil, rating: nil, targetId: r, targetTitle: "The Palace Archivist", createdAt: day(0.3)))
            s.activities.append(ActivityItem(id: UUID(), actorId: s.people[0].id, kind: .commented, subjectUserId: me.id, showId: 900002,
                                             showName: "The Palace Archivist", posterPath: nil, rating: nil, targetId: r, targetTitle: "The Palace Archivist", createdAt: day(20)))
        }
        s.activities.append(ActivityItem(id: UUID(), actorId: s.people[2].id, kind: .followed, subjectUserId: me.id, showId: nil, showName: nil,
                                         posterPath: nil, rating: nil, targetId: nil, targetTitle: nil, createdAt: day(0.6)))
        return s
    }

    static let bios: [String: String] = [
        "moonlit_mina": "Healing dramas, slow burns and anything with letters.",
        "seoulsearcher": "Historical mysteries are my weakness.",
        "kimchi_and_chill": "Thrillers by night, romcoms by day.",
        "ost_obsessed": "I rate dramas by their soundtrack. Sorry.",
        "hallyu_hana": "Ranking every palace drama, one list at a time.",
        "palace_pundit": "Sageuk scholar (self-appointed).",
    ]
}
