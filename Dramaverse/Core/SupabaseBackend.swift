import Foundation
import Supabase
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Live backend on Supabase (Postgres + RLS, Auth, Storage, Edge Functions).
/// Schema: supabase/migrations. Row structs mirror the SQL columns exactly.
final class SupabaseBackend: Backend {
    let client: SupabaseClient
    var isLive: Bool { true }

    init(url: URL, anonKey: String) {
        #if canImport(Darwin)
        client = SupabaseClient(supabaseURL: url, supabaseKey: anonKey)   // Keychain session storage
        #else
        client = SupabaseClient(supabaseURL: url, supabaseKey: anonKey,
                                options: SupabaseClientOptions(auth: .init(storage: MemoryAuthStorage())))
        #endif
    }

    private func uid() async throws -> UUID {
        guard let id = try? await client.auth.session.user.id else { throw BackendError.notSignedIn }
        return id
    }

    @discardableResult
    private func wrap<T>(_ work: () async throws -> T) async throws -> T {
        do { return try await work() } catch let e as BackendError { throw e } catch {
            let text = String(describing: error)
            if text.contains("profanity") { throw BackendError.profanity }
            if text.contains("terms_not_accepted") || text.contains("row-level security") { throw BackendError.termsNotAccepted }
            if text.contains("plus_required") { throw BackendError.plusRequired }
            throw BackendError.server(error.localizedDescription)
        }
    }

    // MARK: Rows

    static let authorColumns = "id,username,avatar_url,avatar_is_gif,aura,name_color,is_plus,badges"

    struct ProfileRow: Codable, Sendable {
        var id: UUID
        var username: String
        var bio: String?
        var avatar_url: String?
        var avatar_is_gif: Bool?
        var aura: String?
        var name_color: String?
        var is_plus: Bool?
        var badges: [String]?
        var notify_new_episodes: Bool?
        var created_at: Date?

        var profile: Profile {
            Profile(id: id, username: username, bio: bio ?? "", avatarURL: avatar_url, avatarIsGIF: avatar_is_gif ?? false,
                    aura: AvatarAura(rawValue: aura ?? "") ?? .none, nameColor: NameColor(rawValue: name_color ?? "") ?? .standard,
                    isPlus: is_plus ?? false, badges: badges ?? [], notifyNewEpisodes: notify_new_episodes ?? true, createdAt: created_at ?? Date())
        }
        var publicProfile: PublicProfile { profile.publicProfile }
    }

    struct LibraryRow: Codable, Sendable {
        var user_id: UUID
        var show_id: Int
        var status: String
        var show_name: String
        var poster_path: String?
        var genres: [String]
        var total_episodes: Int
        var runtime_minutes: Int
        var year: String?
        var updated_at: Date?

        init(user: UUID, status: WatchStatus, s: DramaSnapshot) {
            user_id = user; show_id = s.showId; self.status = status.rawValue; show_name = s.name; poster_path = s.posterPath
            genres = s.genres; total_episodes = s.totalEpisodes; runtime_minutes = s.runtimeMinutes; year = s.year; updated_at = Date()
        }
        var snapshot: DramaSnapshot {
            DramaSnapshot(showId: show_id, name: show_name, posterPath: poster_path, genres: genres, totalEpisodes: total_episodes,
                          runtimeMinutes: runtime_minutes, year: year)
        }
    }

    struct ListRow: Codable, Sendable {
        var id: UUID
        var user_id: UUID
        var name: String
        var emoji: String?
        var created_at: Date?
        var custom_list_items: [ListItemRow]?
    }

    struct ListItemRow: Codable, Sendable {
        var list_id: UUID
        var show_id: Int
        var show_name: String
        var poster_path: String?
        var genres: [String]
        var total_episodes: Int
        var runtime_minutes: Int
        var year: String?
        var snapshot: DramaSnapshot {
            DramaSnapshot(showId: show_id, name: show_name, posterPath: poster_path, genres: genres, totalEpisodes: total_episodes,
                          runtimeMinutes: runtime_minutes, year: year)
        }
    }

    struct ProgressRow: Codable, Sendable {
        var user_id: UUID
        var show_id: Int
        var season_number: Int
        var episode_number: Int
        var runtime_minutes: Int
        var watched_at: Date
    }

    struct ReviewRow: Codable, Sendable {
        var id: UUID?
        var user_id: UUID
        var show_id: Int
        var show_name: String
        var rating: Int
        var body: String
        var contains_spoilers: Bool
        var created_at: Date?
        var author: ProfileRow?
        var review: Review {
            Review(id: id ?? UUID(), userId: user_id, showId: show_id, showName: show_name, rating: rating, body: body,
                   containsSpoilers: contains_spoilers, createdAt: created_at ?? Date(), author: author?.publicProfile)
        }
    }

    struct BoardRow: Codable, Sendable { var id: String; var title: String; var subtitle: String; var symbol: String; var sort: Int }

    struct ThreadRow: Codable, Sendable {
        var id: UUID
        var board_id: String
        var show_id: Int?
        var show_name: String?
        var author_id: UUID
        var title: String
        var body: String
        var reply_count: Int
        var like_count: Int
        var created_at: Date
        var author: ProfileRow?
        func thread(liked: Bool) -> ForumThread {
            ForumThread(id: id, boardId: board_id, showId: show_id, showName: show_name, authorId: author_id, title: title, body: body,
                        createdAt: created_at, replyCount: reply_count, likeCount: like_count, likedByMe: liked, author: author?.publicProfile)
        }
    }

    struct NewThread: Codable, Sendable { var board_id: String; var show_id: Int?; var show_name: String?; var author_id: UUID; var title: String; var body: String }

    struct PostRow: Codable, Sendable {
        var id: UUID
        var thread_id: UUID
        var author_id: UUID
        var parent_post_id: UUID?
        var body: String
        var like_count: Int
        var created_at: Date
        var author: ProfileRow?
        func post(liked: Bool) -> Post {
            Post(id: id, threadId: thread_id, authorId: author_id, parentPostId: parent_post_id, body: body, createdAt: created_at,
                 likeCount: like_count, likedByMe: liked, author: author?.publicProfile)
        }
    }

    struct NewPost: Codable, Sendable { var thread_id: UUID; var author_id: UUID; var parent_post_id: UUID?; var body: String }
    struct LikeRow: Codable, Sendable { var user_id: UUID; var target_type: String; var target_id: UUID }
    struct ReportRow: Codable, Sendable { var reporter_id: UUID; var target_type: String; var target_id: UUID; var reason: String; var note: String? }
    struct BlockRow: Codable, Sendable { var blocker_id: UUID; var blocked_id: UUID; var blocked: ProfileRow? }
    struct TermsRow: Codable, Sendable { var user_id: UUID; var version: Int }
    struct DeviceRow: Codable, Sendable { var token: String; var user_id: UUID; var sandbox: Bool; var platform: String }

    // MARK: Auth

    func restoreSession() async -> UUID? { try? await client.auth.session.user.id }

    func signInWithApple(idToken: String, nonce: String) async throws -> UUID {
        try await wrap { try await client.auth.signInWithIdToken(credentials: .init(provider: .apple, idToken: idToken, nonce: nonce)).user.id }
    }

    func signIn(email: String, password: String) async throws -> UUID {
        try await wrap { try await client.auth.signIn(email: email, password: password).user.id }
    }

    func signUp(email: String, password: String) async throws -> UUID {
        let response = try await wrap { try await client.auth.signUp(email: email, password: password) }
        guard let session = response.session else {
            throw BackendError.invalidInput("Check your inbox to confirm your email, then sign in.")
        }
        return session.user.id
    }

    func signOut() async throws { try await client.auth.signOut() }

    func deleteAccount() async throws {
        _ = try await uid()
        try await wrap { try await client.functions.invoke("delete-account", options: FunctionInvokeOptions(method: .post)) }
        try? await client.auth.signOut(scope: .local)
    }

    // MARK: Profile

    func myProfile() async throws -> Profile {
        let id = try await uid()
        return try await wrap {
            let row: ProfileRow = try await client.from("profiles").select().eq("id", value: id).single().execute().value
            return row.profile
        }
    }

    struct ProfilePatch: Encodable, Sendable {
        var username: String?
        var bio: String?
        var name_color: String?
        var aura: String?
        var notify_new_episodes: Bool?
        var avatar_url: String??
        var avatar_is_gif: Bool?

        func encode(to encoder: any Encoder) throws {
            var c = encoder.container(keyedBy: Keys.self)
            try c.encodeIfPresent(username, forKey: .username)
            try c.encodeIfPresent(bio, forKey: .bio)
            try c.encodeIfPresent(name_color, forKey: .name_color)
            try c.encodeIfPresent(aura, forKey: .aura)
            try c.encodeIfPresent(notify_new_episodes, forKey: .notify_new_episodes)
            if let avatar_url { try c.encode(avatar_url, forKey: .avatar_url) }
            try c.encodeIfPresent(avatar_is_gif, forKey: .avatar_is_gif)
        }
        enum Keys: String, CodingKey { case username, bio, name_color, aura, notify_new_episodes, avatar_url, avatar_is_gif }
    }

    private func patchProfile(_ patch: ProfilePatch) async throws -> Profile {
        let id = try await uid()
        return try await wrap {
            let row: ProfileRow = try await client.from("profiles").update(patch).eq("id", value: id).select().single().execute().value
            return row.profile
        }
    }

    func updateProfile(_ update: ProfileUpdate) async throws -> Profile {
        if let u = update.username, !Self.validUsername(u) {
            throw BackendError.invalidInput("Usernames are 3–20 letters, numbers, _ or . and must be clean.")
        }
        if let b = update.bio, ProfanityFilter.shared.containsProfanity(b) { throw BackendError.profanity }
        return try await patchProfile(ProfilePatch(username: update.username, bio: update.bio.map { String($0.prefix(160)) },
                                                   name_color: update.nameColor?.rawValue, aura: update.aura?.rawValue,
                                                   notify_new_episodes: update.notifyNewEpisodes))
    }

    func uploadAvatar(_ data: Data, isGIF: Bool) async throws -> Profile {
        let id = try await uid()
        guard data.count <= 5_000_000 else { throw BackendError.invalidInput("Please choose an image under 5 MB.") }
        let path = "\(id.uuidString.lowercased())/avatar-\(Int(Date().timeIntervalSince1970)).\(isGIF ? "gif" : "jpg")"
        let url: URL = try await wrap {
            let bucket = client.storage.from("avatars")
            try await bucket.upload(path, data: data, options: FileOptions(cacheControl: "31536000", contentType: isGIF ? "image/gif" : "image/jpeg", upsert: true))
            return try bucket.getPublicURL(path: path)
        }
        return try await patchProfile(ProfilePatch(avatar_url: .some(url.absoluteString), avatar_is_gif: isGIF))
    }

    func removeAvatar() async throws -> Profile {
        try await patchProfile(ProfilePatch(avatar_url: .some(nil), avatar_is_gif: false))
    }

    func profile(id: UUID) async throws -> PublicProfile? {
        try await wrap {
            let rows: [ProfileRow] = try await client.from("profiles").select(Self.authorColumns).eq("id", value: id).limit(1).execute().value
            return rows.first?.publicProfile
        }
    }

    func syncPlus(originalTransactionId: UInt64?) async throws {
        _ = try await uid()
        struct Body: Encodable, Sendable { var original_transaction_id: String? }
        try await wrap {
            try await client.functions.invoke("sync-plus", options: FunctionInvokeOptions(
                body: Body(original_transaction_id: originalTransactionId.map(String.init))))
        }
    }

    // MARK: Library

    func library() async throws -> [LibraryItem] {
        let id = try await uid()
        return try await wrap {
            let rows: [LibraryRow] = try await client.from("library_items").select().eq("user_id", value: id)
                .order("updated_at", ascending: false).execute().value
            return rows.compactMap { r in
                WatchStatus(rawValue: r.status).map { LibraryItem(showId: r.show_id, status: $0, snapshot: r.snapshot, updatedAt: r.updated_at ?? Date()) }
            }
        }
    }

    func setStatus(_ status: WatchStatus?, for snapshot: DramaSnapshot) async throws {
        let id = try await uid()
        try await wrap {
            if let status {
                try await client.from("library_items").upsert(LibraryRow(user: id, status: status, s: snapshot), onConflict: "user_id,show_id",
                                                              returning: .minimal).execute()
            } else {
                try await client.from("library_items").delete().eq("user_id", value: id).eq("show_id", value: snapshot.showId).execute()
            }
        }
    }

    func customLists() async throws -> [CustomList] {
        let id = try await uid()
        return try await wrap {
            let rows: [ListRow] = try await client.from("custom_lists").select("*, custom_list_items(*)").eq("user_id", value: id)
                .order("created_at").execute().value
            return rows.map { CustomList(id: $0.id, name: $0.name, emoji: $0.emoji, items: ($0.custom_list_items ?? []).map(\.snapshot), createdAt: $0.created_at ?? Date()) }
        }
    }

    func createList(name: String, emoji: String?) async throws -> CustomList {
        let id = try await uid()
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        guard (1...40).contains(trimmed.count) else { throw BackendError.invalidInput("List names are 1–40 characters.") }
        if ProfanityFilter.shared.containsProfanity(trimmed) { throw BackendError.profanity }
        return try await wrap {
            let row: ListRow = try await client.from("custom_lists")
                .insert(ListRow(id: UUID(), user_id: id, name: trimmed, emoji: emoji, created_at: Date())).select().single().execute().value
            return CustomList(id: row.id, name: row.name, emoji: row.emoji, items: [], createdAt: row.created_at ?? Date())
        }
    }

    func deleteList(id: UUID) async throws {
        try await wrap { try await client.from("custom_lists").delete().eq("id", value: id).execute() }
    }

    func addToList(id: UUID, snapshot s: DramaSnapshot) async throws {
        let row = ListItemRow(list_id: id, show_id: s.showId, show_name: s.name, poster_path: s.posterPath, genres: s.genres,
                              total_episodes: s.totalEpisodes, runtime_minutes: s.runtimeMinutes, year: s.year)
        try await wrap { try await client.from("custom_list_items").upsert(row, onConflict: "list_id,show_id", returning: .minimal).execute() }
    }

    func removeFromList(id: UUID, showId: Int) async throws {
        try await wrap { try await client.from("custom_list_items").delete().eq("list_id", value: id).eq("show_id", value: showId).execute() }
    }

    // MARK: Progress

    func progress() async throws -> [EpisodeProgress] {
        let id = try await uid()
        return try await wrap {
            let rows: [ProgressRow] = try await client.from("episode_progress").select().eq("user_id", value: id).limit(10_000).execute().value
            return rows.map { EpisodeProgress(showId: $0.show_id, seasonNumber: $0.season_number, episodeNumber: $0.episode_number,
                                              runtimeMinutes: $0.runtime_minutes, watchedAt: $0.watched_at) }
        }
    }

    func setWatched(showId: Int, season: Int, episodes: [Int], runtime: Int, watched: Bool) async throws {
        let id = try await uid()
        guard !episodes.isEmpty else { return }
        try await wrap {
            if watched {
                let rows = episodes.map { ProgressRow(user_id: id, show_id: showId, season_number: season, episode_number: $0, runtime_minutes: runtime, watched_at: Date()) }
                try await client.from("episode_progress").upsert(rows, onConflict: "user_id,show_id,season_number,episode_number",
                                                                 returning: .minimal, ignoreDuplicates: true).execute()
            } else {
                try await client.from("episode_progress").delete().eq("user_id", value: id).eq("show_id", value: showId)
                    .eq("season_number", value: season).in("episode_number", values: episodes).execute()
            }
        }
    }

    // MARK: Reviews

    private static let reviewSelect = "id,user_id,show_id,show_name,rating,body,contains_spoilers,created_at,author:profiles!reviews_user_id_fkey(\(authorColumns))"

    func reviews(showId: Int) async throws -> [Review] {
        try await wrap {
            let rows: [ReviewRow] = try await client.from("reviews").select(Self.reviewSelect).eq("show_id", value: showId)
                .order("created_at", ascending: false).limit(100).execute().value
            return rows.map(\.review)
        }
    }

    func myReviews() async throws -> [Review] {
        let id = try await uid()
        return try await wrap {
            let rows: [ReviewRow] = try await client.from("reviews").select(Self.reviewSelect).eq("user_id", value: id).execute().value
            return rows.map(\.review)
        }
    }

    func saveReview(showId: Int, showName: String, rating: Int, body: String, spoilers: Bool) async throws {
        let id = try await uid()
        guard (1...10).contains(rating) else { throw BackendError.invalidInput("Ratings go from 1 to 10.") }
        if !body.isEmpty { try validatePost(body) }
        let row = ReviewRow(id: nil, user_id: id, show_id: showId, show_name: showName, rating: rating,
                            body: body.trimmingCharacters(in: .whitespacesAndNewlines), contains_spoilers: spoilers)
        try await wrap { try await client.from("reviews").upsert(row, onConflict: "user_id,show_id", returning: .minimal).execute() }
    }

    func deleteReview(showId: Int) async throws {
        let id = try await uid()
        try await wrap { try await client.from("reviews").delete().eq("user_id", value: id).eq("show_id", value: showId).execute() }
    }

    // MARK: Community

    func boards() async throws -> [Board] {
        try await wrap {
            let rows: [BoardRow] = try await client.from("boards").select().order("sort").execute().value
            return rows.map { Board(id: $0.id, title: $0.title, subtitle: $0.subtitle, symbol: $0.symbol, sort: $0.sort) }
        }
    }

    private func myLikes(_ type: ReportTarget, ids: [UUID]) async -> Set<UUID> {
        guard !ids.isEmpty, let me = try? await uid() else { return [] }
        let rows: [LikeRow] = (try? await client.from("likes").select().eq("user_id", value: me).eq("target_type", value: type.rawValue)
            .in("target_id", values: ids).execute().value) ?? []
        return Set(rows.map(\.target_id))
    }

    private static let threadSelect = "*,author:profiles!threads_author_id_fkey(\(authorColumns))"
    private static let postSelect = "*,author:profiles!posts_author_id_fkey(\(authorColumns))"

    func threads(boardId: String?, showId: Int?) async throws -> [ForumThread] {
        let rows: [ThreadRow] = try await wrap {
            var q = client.from("threads").select(Self.threadSelect)
            if let boardId { q = q.eq("board_id", value: boardId) }
            if let showId { q = q.eq("show_id", value: showId) }
            return try await q.order("created_at", ascending: false).limit(100).execute().value
        }
        let liked = await myLikes(.thread, ids: rows.map(\.id))
        return rows.map { $0.thread(liked: liked.contains($0.id)) }
    }

    func createThread(boardId: String, showId: Int?, showName: String?, title: String, body: String) async throws -> ForumThread {
        let id = try await uid()
        try validatePost(title, min: 3)
        try validatePost(body)
        guard try await hasAcceptedTerms(version: Legal.termsVersion) else { throw BackendError.termsNotAccepted }
        return try await wrap {
            let row: ThreadRow = try await client.from("threads")
                .insert(NewThread(board_id: boardId, show_id: showId, show_name: showName, author_id: id, title: String(title.prefix(120)), body: body))
                .select(Self.threadSelect).single().execute().value
            return row.thread(liked: false)
        }
    }

    func posts(threadId: UUID) async throws -> [Post] {
        let rows: [PostRow] = try await wrap {
            try await client.from("posts").select(Self.postSelect).eq("thread_id", value: threadId).order("created_at").limit(500).execute().value
        }
        let liked = await myLikes(.post, ids: rows.map(\.id))
        return rows.map { $0.post(liked: liked.contains($0.id)) }
    }

    func reply(threadId: UUID, parentPostId: UUID?, body: String) async throws -> Post {
        let id = try await uid()
        try validatePost(body)
        guard try await hasAcceptedTerms(version: Legal.termsVersion) else { throw BackendError.termsNotAccepted }
        return try await wrap {
            let row: PostRow = try await client.from("posts").insert(NewPost(thread_id: threadId, author_id: id, parent_post_id: parentPostId, body: body))
                .select(Self.postSelect).single().execute().value
            return row.post(liked: false)
        }
    }

    func setLike(target: ReportTarget, id: UUID, liked: Bool) async throws {
        let me = try await uid()
        try await wrap {
            if liked {
                try await client.from("likes").upsert(LikeRow(user_id: me, target_type: target.rawValue, target_id: id),
                                                      onConflict: "user_id,target_type,target_id", returning: .minimal, ignoreDuplicates: true).execute()
            } else {
                try await client.from("likes").delete().eq("user_id", value: me).eq("target_type", value: target.rawValue).eq("target_id", value: id).execute()
            }
        }
    }

    func deleteOwn(target: ReportTarget, id: UUID) async throws {
        let table: String
        switch target {
        case .thread: table = "threads"
        case .post: table = "posts"
        case .review: table = "reviews"
        case .user: return
        }
        try await wrap { try await client.from(table).delete().eq("id", value: id).execute() }
    }

    func report(target: ReportTarget, id: UUID, reason: ReportReason, note: String?) async throws {
        let me = try await uid()
        try await wrap {
            try await client.from("reports").upsert(ReportRow(reporter_id: me, target_type: target.rawValue, target_id: id, reason: reason.rawValue, note: note),
                                                    onConflict: "reporter_id,target_type,target_id", returning: .minimal).execute()
        }
    }

    func block(userId: UUID) async throws {
        let me = try await uid()
        try await wrap {
            try await client.from("blocks").upsert(BlockRow(blocker_id: me, blocked_id: userId), onConflict: "blocker_id,blocked_id",
                                                   returning: .minimal, ignoreDuplicates: true).execute()
        }
    }

    func unblock(userId: UUID) async throws {
        let me = try await uid()
        try await wrap { try await client.from("blocks").delete().eq("blocker_id", value: me).eq("blocked_id", value: userId).execute() }
    }

    func blockedUsers() async throws -> [PublicProfile] {
        let me = try await uid()
        return try await wrap {
            let rows: [BlockRow] = try await client.from("blocks").select("blocker_id,blocked_id,blocked:profiles!blocks_blocked_id_fkey(\(Self.authorColumns))")
                .eq("blocker_id", value: me).execute().value
            return rows.compactMap { $0.blocked?.publicProfile }
        }
    }

    func hasAcceptedTerms(version: Int) async throws -> Bool {
        let me = try await uid()
        return try await wrap {
            let rows: [TermsRow] = try await client.from("terms_acceptances").select().eq("user_id", value: me).gte("version", value: version).execute().value
            return !rows.isEmpty
        }
    }

    func acceptTerms(version: Int) async throws {
        let me = try await uid()
        try await wrap {
            try await client.from("terms_acceptances").upsert(TermsRow(user_id: me, version: version), onConflict: "user_id,version",
                                                              returning: .minimal, ignoreDuplicates: true).execute()
        }
    }

    // MARK: Push

    func registerDevice(token: String, sandbox: Bool) async throws {
        let me = try await uid()
        try await wrap {
            try await client.from("device_tokens").upsert(DeviceRow(token: token, user_id: me, sandbox: sandbox, platform: "ios"),
                                                          onConflict: "token", returning: .minimal).execute()
        }
    }
}

#if !canImport(Darwin)
/// Linux test harness only; the iOS app keeps the session in the Keychain.
final class MemoryAuthStorage: AuthLocalStorage, @unchecked Sendable {
    private var values: [String: Data] = [:]
    private let lock = NSLock()
    func store(key: String, value: Data) throws { lock.withLock { values[key] = value } }
    func retrieve(key: String) throws -> Data? { lock.withLock { values[key] } }
    func remove(key: String) throws { lock.withLock { _ = values.removeValue(forKey: key) } }
}
#endif
