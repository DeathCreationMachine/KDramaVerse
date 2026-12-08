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
        var reviews: [Review] = []
        var boards: [Board] = []
        var threads: [ForumThread] = []
        var posts: [Post] = []
        var likes: Set<String> = []
        var blocked: Set<UUID> = []
        var acceptedTerms: Int?
        var people: [PublicProfile] = []
        var reports: Int = 0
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
        state.reviews.removeAll { $0.userId == id }
        let fresh = LocalBackend.seed(demoUser: false, plus: false)
        state = State(boards: fresh.boards, threads: state.threads, posts: state.posts, people: fresh.people)
        state.reviews = fresh.reviews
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

    func customLists() async throws -> [CustomList] { _ = try me(); return state.lists }

    func createList(name: String, emoji: String?) async throws -> CustomList {
        _ = try me()
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        guard (1...40).contains(trimmed.count) else { throw BackendError.invalidInput("List names are 1–40 characters.") }
        if ProfanityFilter.shared.containsProfanity(trimmed) { throw BackendError.profanity }
        let list = CustomList(id: UUID(), name: trimmed, emoji: emoji, items: [], createdAt: Date())
        state.lists.append(list)
        save()
        return list
    }

    func deleteList(id: UUID) async throws { _ = try me(); state.lists.removeAll { $0.id == id }; save() }

    func addToList(id: UUID, snapshot: DramaSnapshot) async throws {
        _ = try me()
        guard let i = state.lists.firstIndex(where: { $0.id == id }) else { return }
        if !state.lists[i].items.contains(where: { $0.showId == snapshot.showId }) { state.lists[i].items.append(snapshot) }
        save()
    }

    func removeFromList(id: UUID, showId: Int) async throws {
        _ = try me()
        guard let i = state.lists.firstIndex(where: { $0.id == id }) else { return }
        state.lists[i].items.removeAll { $0.showId == showId }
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

    // MARK: Reviews

    private func withAuthor(_ r: Review) -> Review {
        var r = r
        r.author = r.userId == state.me?.id ? state.me?.publicProfile : state.people.first { $0.id == r.userId }
        return r
    }

    func reviews(showId: Int) async throws -> [Review] {
        state.reviews.filter { $0.showId == showId && !state.blocked.contains($0.userId) }
            .sorted { $0.createdAt > $1.createdAt }.map(withAuthor)
    }

    func myReviews() async throws -> [Review] {
        let id = try me().id
        return state.reviews.filter { $0.userId == id }.map(withAuthor)
    }

    func saveReview(showId: Int, showName: String, rating: Int, body: String, spoilers: Bool) async throws {
        let id = try me().id
        guard (1...10).contains(rating) else { throw BackendError.invalidInput("Ratings go from 1 to 10.") }
        if !body.isEmpty { try validatePost(body) }
        state.reviews.removeAll { $0.userId == id && $0.showId == showId }
        state.reviews.append(Review(id: UUID(), userId: id, showId: showId, showName: showName, rating: rating,
                                    body: body.trimmingCharacters(in: .whitespacesAndNewlines), containsSpoilers: spoilers, createdAt: Date()))
        save()
    }

    func deleteReview(showId: Int) async throws {
        let id = try me().id
        state.reviews.removeAll { $0.userId == id && $0.showId == showId }
        save()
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
        save()
    }

    func deleteOwn(target: ReportTarget, id: UUID) async throws {
        let me = try me().id
        switch target {
        case .thread: state.threads.removeAll { $0.id == id && $0.authorId == me }; state.posts.removeAll { $0.threadId == id }
        case .post: state.posts.removeAll { $0.id == id && $0.authorId == me }
        case .review: state.reviews.removeAll { $0.id == id && $0.userId == me }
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
        let showNames: [Int: String] = Dictionary(MockDramaService.seeds.map { ($0.id, $0.name) }, uniquingKeysWith: { a, _ in a })
        func review(_ who: Int, _ show: Int, _ rating: Int, _ body: String, _ h: Double) -> Review {
            Review(id: UUID(), userId: s.people[who].id, showId: show, showName: showNames[show] ?? "", rating: rating, body: body, containsSpoilers: false, createdAt: ago(h))
        }
        s.reviews = [
            review(0, 900001, 9, "Gentle, beautifully shot and the letters had me in tears. A slow burn that pays off.", 5),
            review(2, 900001, 8, "Lovely chemistry between the leads. The middle episodes drag a little.", 30),
            review(1, 900002, 10, "Clever mystery with a royal court twist. Every episode ends on a hook.", 50),
            review(3, 900003, 8, "Atmospheric and tense. The rain scenes are gorgeous.", 70),
        ]
        guard demoUser else { return s }

        let me = Profile(id: UUID(uuidString: "00000000-0000-0000-0000-0000000000AA")!, username: "drama_dreamer",
                         bio: "Romance & palace dramas. Always one more episode.", avatarURL: nil, avatarIsGIF: false,
                         aura: plus ? .petals : .none, nameColor: plus ? .rose : .standard, isPlus: plus,
                         badges: plus ? ["plus_member", "golden_hanbok", "first_review"] : ["first_review"],
                         notifyNewEpisodes: true, createdAt: ago(24 * 200))
        s.me = me
        s.signedIn = true
        s.acceptedTerms = Legal.termsVersion
        let mock = MockDramaService.seeds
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
        let myRatings: [(Int, Int, String)] = [(1, 10, "Best historical mystery I've seen in years."), (3, 9, "The finale wrapped every loop perfectly."),
                                               (9, 8, "Warm, funny and the flower shop scenes are gorgeous."), (6, 7, "Charming but predictable."),
                                               (11, 5, "Couldn't connect with the siblings, dropped at episode 3.")]
        for (idx, rating, body) in myRatings {
            s.reviews.append(Review(id: UUID(), userId: me.id, showId: mock[idx].id, showName: mock[idx].name, rating: rating, body: body, containsSpoilers: false, createdAt: ago(100)))
        }
        s.lists = [
            CustomList(id: UUID(), name: "Rainy Day Comfort", emoji: "☔️", items: [9, 4, 11].map { MockDramaService.detail(mock[$0]).snapshot }, createdAt: ago(300)),
            CustomList(id: UUID(), name: "Palace Intrigue", emoji: "👑", items: [1, 6].map { MockDramaService.detail(mock[$0]).snapshot }, createdAt: ago(400)),
        ]
        return s
    }
}
