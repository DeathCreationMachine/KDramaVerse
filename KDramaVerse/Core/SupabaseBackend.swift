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
        var description: String?
        var ranked: Bool?
        var is_public: Bool?
        var like_count: Int?
        var comment_count: Int?
        var created_at: Date?
        var custom_list_items: [ListItemRow]?
        var owner: ProfileRow?
        func list(liked: Bool) -> CustomList {
            CustomList(id: id, ownerId: user_id, name: name, emoji: emoji, description: description ?? "", ranked: ranked ?? false,
                       isPublic: is_public ?? true, entries: (custom_list_items ?? []).map(\.entry), createdAt: created_at ?? Date(),
                       likeCount: like_count ?? 0, commentCount: comment_count ?? 0, likedByMe: liked, owner: owner?.publicProfile)
        }
    }

    struct NewList: Codable, Sendable {
        var id: UUID?
        var user_id: UUID
        var name: String
        var emoji: String?
        var description: String
        var ranked: Bool
        var is_public: Bool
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
        var position: Int?
        var note: String?
        var snapshot: DramaSnapshot {
            DramaSnapshot(showId: show_id, name: show_name, posterPath: poster_path, genres: genres, totalEpisodes: total_episodes,
                          runtimeMinutes: runtime_minutes, year: year)
        }
        var entry: ListEntry { ListEntry(snapshot: snapshot, position: position ?? 0, note: note ?? "") }
        init(list: UUID, s: DramaSnapshot, position: Int, note: String) {
            list_id = list; show_id = s.showId; show_name = s.name; poster_path = s.posterPath; genres = s.genres
            total_episodes = s.totalEpisodes; runtime_minutes = s.runtimeMinutes; year = s.year; self.position = position; self.note = note
        }
    }

    struct LogRow: Codable, Sendable {
        var id: UUID?
        var user_id: UUID
        var show_id: Int
        var show_name: String
        var poster_path: String?
        var season_number: Int?
        var episode_number: Int?
        var watched_on: String
        var rating: Int?
        var liked: Bool
        var rewatch: Bool
        var review: String
        var contains_spoilers: Bool
        var tags: [String]
        var like_count: Int?
        var comment_count: Int?
        var created_at: Date?
        var author: ProfileRow?
        func entry(liked mine: Bool) -> LogEntry {
            LogEntry(id: id ?? UUID(), userId: user_id, showId: show_id, showName: show_name, posterPath: poster_path,
                     seasonNumber: season_number, episodeNumber: episode_number, watchedOn: DateParsing.localDay(watched_on) ?? Date(),
                     rating: rating, liked: liked, rewatch: rewatch, review: review, containsSpoilers: contains_spoilers, tags: tags,
                     createdAt: created_at ?? Date(), likeCount: like_count ?? 0, commentCount: comment_count ?? 0, likedByMe: mine,
                     author: author?.publicProfile)
        }
        func encode(to encoder: any Encoder) throws {
            var c = encoder.container(keyedBy: Keys.self)
            try c.encodeIfPresent(id, forKey: .id)
            try c.encode(user_id, forKey: .user_id); try c.encode(show_id, forKey: .show_id); try c.encode(show_name, forKey: .show_name)
            try c.encode(poster_path, forKey: .poster_path); try c.encode(season_number, forKey: .season_number)
            try c.encode(episode_number, forKey: .episode_number); try c.encode(watched_on, forKey: .watched_on)
            try c.encode(rating, forKey: .rating); try c.encode(liked, forKey: .liked); try c.encode(rewatch, forKey: .rewatch)
            try c.encode(review, forKey: .review); try c.encode(contains_spoilers, forKey: .contains_spoilers); try c.encode(tags, forKey: .tags)
        }
        enum Keys: String, CodingKey {
            case id, user_id, show_id, show_name, poster_path, season_number, episode_number, watched_on, rating, liked, rewatch, review, contains_spoilers, tags
        }
    }

    struct RatingRow: Codable, Sendable {
        var user_id: UUID
        var show_id: Int
        var show_name: String
        var poster_path: String?
        var rating: Int?
        var liked: Bool
        func encode(to encoder: any Encoder) throws {
            var c = encoder.container(keyedBy: Keys.self)
            try c.encode(user_id, forKey: .user_id); try c.encode(show_id, forKey: .show_id); try c.encode(show_name, forKey: .show_name)
            try c.encode(poster_path, forKey: .poster_path); try c.encode(rating, forKey: .rating); try c.encode(liked, forKey: .liked)
        }
        enum Keys: String, CodingKey { case user_id, show_id, show_name, poster_path, rating, liked }
    }

    struct FollowRow: Codable, Sendable {
        var follower_id: UUID
        var followee_id: UUID
        var follower: ProfileRow?
        var followee: ProfileRow?
    }

    struct FavoriteRow: Codable, Sendable { var user_id: UUID; var position: Int; var show_id: Int; var show_name: String; var poster_path: String? }

    struct CommentRow: Codable, Sendable {
        var id: UUID
        var target_type: String
        var target_id: UUID
        var author_id: UUID
        var body: String
        var created_at: Date
        var author: ProfileRow?
        var comment: Comment {
            Comment(id: id, targetType: CommentTarget(rawValue: target_type) ?? .log, targetId: target_id, authorId: author_id, body: body,
                    createdAt: created_at, author: author?.publicProfile)
        }
    }
    struct NewComment: Codable, Sendable { var target_type: String; var target_id: UUID; var author_id: UUID; var body: String }

    struct ActivityRow: Codable, Sendable {
        var id: UUID
        var actor_id: UUID
        var kind: String
        var subject_user_id: UUID?
        var show_id: Int?
        var show_name: String?
        var poster_path: String?
        var rating: Int?
        var target_id: UUID?
        var target_title: String?
        var created_at: Date
        var actor: ProfileRow?
        var subject: ProfileRow?
        var item: ActivityItem? {
            ActivityKind(rawValue: kind).map {
                ActivityItem(id: id, actorId: actor_id, kind: $0, subjectUserId: subject_user_id, showId: show_id, showName: show_name,
                             posterPath: poster_path, rating: rating, targetId: target_id, targetTitle: target_title, createdAt: created_at,
                             actor: actor?.publicProfile, subject: subject?.publicProfile)
            }
        }
    }

    struct HistogramRow: Codable, Sendable { var counts: [Int]?; var likes: Int?; var watched: Int? }
    struct SummaryRow: Codable, Sendable {
        var followers: Int; var following: Int; var is_following: Bool; var dramas_watched: Int; var this_year: Int; var list_count: Int
    }
    struct TrendingRow: Codable, Sendable { var show_id: Int; var show_name: String?; var poster_path: String?; var friends: Int }

    struct ProgressRow: Codable, Sendable {
        var user_id: UUID
        var show_id: Int
        var season_number: Int
        var episode_number: Int
        var runtime_minutes: Int
        var watched_at: Date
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

    func watchlist(userId: UUID) async throws -> [DramaSnapshot] {
        try await wrap {
            let rows: [LibraryRow] = try await client.from("library_items").select().eq("user_id", value: userId)
                .eq("status", value: WatchStatus.planToWatch.rawValue).order("updated_at", ascending: false).limit(500).execute().value
            return rows.map(\.snapshot)
        }
    }

    // MARK: Lists

    private static let listSelect = "*,custom_list_items(*),owner:profiles!custom_lists_user_id_fkey(\(authorColumns))"

    private func decorateLists(_ rows: [ListRow]) async -> [CustomList] {
        let liked = await myLikes(.list, ids: rows.map(\.id))
        return rows.map { $0.list(liked: liked.contains($0.id)) }
    }

    func lists(ownerId: UUID?) async throws -> [CustomList] {
        let owner: UUID
        if let ownerId { owner = ownerId } else { owner = try await uid() }
        let rows: [ListRow] = try await wrap {
            try await client.from("custom_lists").select(Self.listSelect).eq("user_id", value: owner).order("created_at", ascending: false).execute().value
        }
        return await decorateLists(rows)
    }

    func list(id: UUID) async throws -> CustomList? {
        let rows: [ListRow] = try await wrap {
            try await client.from("custom_lists").select(Self.listSelect).eq("id", value: id).limit(1).execute().value
        }
        return await decorateLists(rows).first
    }

    func popularLists(showId: Int?) async throws -> [CustomList] {
        let rows: [ListRow] = try await wrap {
            if let showId {
                let items: [ListItemRow] = try await client.from("custom_list_items").select().eq("show_id", value: showId).limit(200).execute().value
                let ids = Array(Set(items.map(\.list_id)))
                guard !ids.isEmpty else { return [] }
                return try await client.from("custom_lists").select(Self.listSelect).eq("is_public", value: true).in("id", values: ids)
                    .order("like_count", ascending: false).limit(20).execute().value
            }
            return try await client.from("custom_lists").select(Self.listSelect).eq("is_public", value: true)
                .order("like_count", ascending: false).limit(30).execute().value
        }
        return await decorateLists(rows)
    }

    func saveList(_ draft: ListDraft) async throws -> CustomList {
        let me = try await uid()
        let name = draft.name.trimmingCharacters(in: .whitespaces)
        guard (1...60).contains(name.count) else { throw BackendError.invalidInput("List names are 1–60 characters.") }
        if ProfanityFilter.shared.containsProfanity(name) { throw BackendError.profanity }
        if !draft.description.isEmpty { try validatePost(draft.description) }
        for e in draft.entries where !e.note.isEmpty { try validatePost(e.note) }
        let listId = draft.id ?? UUID()
        try await wrap {
            let row = NewList(id: listId, user_id: me, name: name, emoji: draft.emoji, description: draft.description, ranked: draft.ranked, is_public: draft.isPublic)
            try await client.from("custom_lists").upsert(row, onConflict: "id", returning: .minimal).execute()
            // Replace entries so order and notes always match the editor.
            try await client.from("custom_list_items").delete().eq("list_id", value: listId).execute()
            let items = draft.entries.enumerated().map { ListItemRow(list: listId, s: $0.element.snapshot, position: $0.offset + 1, note: $0.element.note) }
            if !items.isEmpty { try await client.from("custom_list_items").insert(items, returning: .minimal).execute() }
        }
        guard let saved = try await list(id: listId) else { throw BackendError.server("Couldn't load the saved list.") }
        return saved
    }

    func deleteList(id: UUID) async throws {
        try await wrap { try await client.from("custom_lists").delete().eq("id", value: id).execute() }
    }

    func addToList(id: UUID, snapshot s: DramaSnapshot) async throws {
        try await wrap {
            let existing: [ListItemRow] = try await client.from("custom_list_items").select().eq("list_id", value: id).execute().value
            guard !existing.contains(where: { $0.show_id == s.showId }) else { return }
            let row = ListItemRow(list: id, s: s, position: (existing.compactMap(\.position).max() ?? 0) + 1, note: "")
            try await client.from("custom_list_items").insert(row, returning: .minimal).execute()
        }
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

    // MARK: Diary & reviews

    private static let logSelect = "*,author:profiles!log_entries_user_id_fkey(\(authorColumns))"

    private func decorateLogs(_ rows: [LogRow]) async -> [LogEntry] {
        let liked = await myLikes(.log, ids: rows.compactMap(\.id))
        return rows.map { $0.entry(liked: $0.id.map(liked.contains) ?? false) }
    }

    func saveLog(_ draft: LogDraft) async throws -> LogEntry {
        let me = try await uid()
        if let r = draft.rating, !(1...10).contains(r) { throw BackendError.invalidInput("Ratings go from ½ to 5 stars.") }
        let review = draft.review.trimmingCharacters(in: .whitespacesAndNewlines)
        if !review.isEmpty {
            try validatePost(review)
            guard try await hasAcceptedTerms(version: Legal.termsVersion) else { throw BackendError.termsNotAccepted }
        }
        let tags = try Self.validateTags(draft.tags)
        let s = draft.snapshot
        let row = LogRow(id: draft.id ?? UUID(), user_id: me, show_id: s.showId, show_name: s.name, poster_path: s.posterPath,
                         season_number: draft.episodeNumber == nil ? nil : (draft.seasonNumber ?? 1), episode_number: draft.episodeNumber,
                         watched_on: DateParsing.localDayString(draft.watchedOn), rating: draft.rating, liked: draft.liked, rewatch: draft.rewatch,
                         review: review, contains_spoilers: draft.containsSpoilers, tags: tags)
        let saved: LogRow = try await wrap {
            try await client.from("log_entries").upsert(row, onConflict: "id").select(Self.logSelect).single().execute().value
        }
        // A whole-series log also sets the drama rating/heart; an episode heart hearts the drama.
        let current = try? await myRating(showId: s.showId)
        if draft.episodeNumber == nil {
            try await setRating(s, rating: draft.rating ?? current?.rating, liked: draft.liked || (current?.liked ?? false))
            if (try? await library())?.first(where: { $0.showId == s.showId })?.status != .completed {
                try await setStatus(.completed, for: s)
            }
        } else if draft.liked && current?.liked != true {
            try await setRating(s, rating: current?.rating, liked: true)
        }
        return saved.entry(liked: false)
    }

    func deleteLog(id: UUID) async throws {
        try await wrap { try await client.from("log_entries").delete().eq("id", value: id).execute() }
    }

    func diary(userId: UUID?) async throws -> [LogEntry] {
        let user: UUID
        if let userId { user = userId } else { user = try await uid() }
        let rows: [LogRow] = try await wrap {
            try await client.from("log_entries").select(Self.logSelect).eq("user_id", value: user)
                .order("watched_on", ascending: false).order("created_at", ascending: false).limit(1000).execute().value
        }
        return await decorateLogs(rows)
    }

    func log(id: UUID) async throws -> LogEntry? {
        let rows: [LogRow] = try await wrap { try await client.from("log_entries").select(Self.logSelect).eq("id", value: id).limit(1).execute().value }
        return await decorateLogs(rows).first
    }

    func popularReviews(showId: Int?) async throws -> [LogEntry] {
        let rows: [LogRow] = try await wrap {
            var q = client.from("log_entries").select(Self.logSelect).neq("review", value: "")
            if let showId { q = q.eq("show_id", value: showId) } else {
                q = q.gte("created_at", value: ISO8601DateFormatter().string(from: Date().addingTimeInterval(-7 * 86_400)))
            }
            return try await q.order("like_count", ascending: false).order("created_at", ascending: false).limit(50).execute().value
        }
        return await decorateLogs(rows)
    }

    func friendsReviews(showId: Int) async throws -> [LogEntry] {
        let ids = try await following(userId: uid()).map(\.id)
        guard !ids.isEmpty else { return [] }
        let rows: [LogRow] = try await wrap {
            try await client.from("log_entries").select(Self.logSelect).eq("show_id", value: showId).in("user_id", values: ids)
                .order("watched_on", ascending: false).limit(50).execute().value
        }
        return await decorateLogs(rows)
    }

    func myRating(showId: Int) async throws -> DramaRating? {
        guard let me = try? await uid() else { return nil }
        return try await wrap {
            let rows: [RatingRow] = try await client.from("drama_ratings").select().eq("user_id", value: me).eq("show_id", value: showId).limit(1).execute().value
            return rows.first.map { DramaRating(showId: $0.show_id, rating: $0.rating, liked: $0.liked) }
        }
    }

    func setRating(_ s: DramaSnapshot, rating: Int?, liked: Bool) async throws {
        let me = try await uid()
        if let r = rating, !(1...10).contains(r) { throw BackendError.invalidInput("Ratings go from ½ to 5 stars.") }
        try await wrap {
            if rating == nil && !liked {
                try await client.from("drama_ratings").delete().eq("user_id", value: me).eq("show_id", value: s.showId).execute()
            } else {
                try await client.from("drama_ratings").upsert(RatingRow(user_id: me, show_id: s.showId, show_name: s.name, poster_path: s.posterPath,
                                                                       rating: rating, liked: liked), onConflict: "user_id,show_id", returning: .minimal).execute()
            }
        }
    }

    func histogram(showId: Int) async throws -> RatingHistogram {
        try await wrap {
            let row: HistogramRow = try await client.rpc("rating_histogram", params: ["p_show": showId]).execute().value
            let counts = row.counts ?? []
            return RatingHistogram(counts: counts.count == 10 ? counts : Array(repeating: 0, count: 10), likes: row.likes ?? 0, watched: row.watched ?? 0)
        }
    }

    func likedDramas(userId: UUID) async throws -> [DramaSnapshot] {
        try await wrap {
            let rows: [RatingRow] = try await client.from("drama_ratings").select().eq("user_id", value: userId).eq("liked", value: true)
                .order("updated_at", ascending: false).limit(500).execute().value
            return rows.map { DramaSnapshot(showId: $0.show_id, name: $0.show_name, posterPath: $0.poster_path, genres: [], totalEpisodes: 0, runtimeMinutes: 60, year: nil) }
        }
    }

    private func likedIds(_ userId: UUID, _ type: ReportTarget) async throws -> [UUID] {
        try await wrap {
            let rows: [LikeRow] = try await client.from("likes").select().eq("user_id", value: userId).eq("target_type", value: type.rawValue)
                .order("created_at", ascending: false).limit(200).execute().value
            return rows.map(\.target_id)
        }
    }

    func likedReviews(userId: UUID) async throws -> [LogEntry] {
        let ids = try await likedIds(userId, .log)
        guard !ids.isEmpty else { return [] }
        let rows: [LogRow] = try await wrap { try await client.from("log_entries").select(Self.logSelect).in("id", values: ids).execute().value }
        return await decorateLogs(rows)
    }

    func likedLists(userId: UUID) async throws -> [CustomList] {
        let ids = try await likedIds(userId, .list)
        guard !ids.isEmpty else { return [] }
        let rows: [ListRow] = try await wrap { try await client.from("custom_lists").select(Self.listSelect).in("id", values: ids).execute().value }
        return await decorateLists(rows)
    }

    // MARK: Social graph

    func member(userId: UUID) async throws -> MemberSummary {
        try await wrap {
            let p: ProfileRow = try await client.from("profiles").select().eq("id", value: userId).single().execute().value
            let s: SummaryRow = try await client.rpc("member_summary", params: ["p_user": userId]).execute().value
            let favs: [FavoriteRow] = try await client.from("favorites").select().eq("user_id", value: userId).order("position").execute().value
            return MemberSummary(profile: p.publicProfile, bio: p.bio ?? "", followers: s.followers, following: s.following, isFollowing: s.is_following,
                                 dramasWatched: s.dramas_watched, thisYear: s.this_year, listCount: s.list_count,
                                 favorites: favs.map { DramaSnapshot(showId: $0.show_id, name: $0.show_name, posterPath: $0.poster_path, genres: [], totalEpisodes: 0, runtimeMinutes: 60, year: nil) })
        }
    }

    func setFollowing(userId: UUID, following: Bool) async throws {
        let me = try await uid()
        guard me != userId else { throw BackendError.invalidInput("You can't follow yourself.") }
        try await wrap {
            if following {
                try await client.from("follows").upsert(FollowRow(follower_id: me, followee_id: userId), onConflict: "follower_id,followee_id",
                                                        returning: .minimal, ignoreDuplicates: true).execute()
            } else {
                try await client.from("follows").delete().eq("follower_id", value: me).eq("followee_id", value: userId).execute()
            }
        }
    }

    func followers(userId: UUID) async throws -> [PublicProfile] {
        try await wrap {
            let rows: [FollowRow] = try await client.from("follows").select("follower_id,followee_id,follower:profiles!follows_follower_id_fkey(\(Self.authorColumns))")
                .eq("followee_id", value: userId).order("created_at", ascending: false).limit(500).execute().value
            return rows.compactMap { $0.follower?.publicProfile }
        }
    }

    func following(userId: UUID) async throws -> [PublicProfile] {
        try await wrap {
            let rows: [FollowRow] = try await client.from("follows").select("follower_id,followee_id,followee:profiles!follows_followee_id_fkey(\(Self.authorColumns))")
                .eq("follower_id", value: userId).order("created_at", ascending: false).limit(500).execute().value
            return rows.compactMap { $0.followee?.publicProfile }
        }
    }

    func searchMembers(_ query: String) async throws -> [PublicProfile] {
        let q = query.trimmingCharacters(in: .whitespaces).filter { $0.isLetter || $0.isNumber || $0 == "_" || $0 == "." }
        guard !q.isEmpty else { return [] }
        return try await wrap {
            let rows: [ProfileRow] = try await client.from("profiles").select(Self.authorColumns).ilike("username", pattern: "%\(q)%").limit(30).execute().value
            return rows.map(\.publicProfile)
        }
    }

    private static let activitySelect = "*,actor:profiles!activities_actor_id_fkey(\(authorColumns)),subject:profiles!activities_subject_user_id_fkey(\(authorColumns))"

    func activity(_ scope: ActivityScope) async throws -> [ActivityItem] {
        let me = try await uid()
        let rows: [ActivityRow] = try await wrap {
            var q = client.from("activities").select(Self.activitySelect)
            switch scope {
            case .friends: q = q.neq("actor_id", value: me).or("subject_user_id.is.null,subject_user_id.neq.\(me.uuidString.lowercased())")
            case .you: q = q.eq("actor_id", value: me)
            case .incoming: q = q.eq("subject_user_id", value: me).neq("actor_id", value: me)
            }
            return try await q.order("created_at", ascending: false).limit(100).execute().value
        }
        return rows.compactMap(\.item)
    }

    func trendingWithFriends() async throws -> [TrendingDrama] {
        try await wrap {
            let rows: [TrendingRow] = try await client.rpc("friends_trending").execute().value
            return rows.map { TrendingDrama(snapshot: DramaSnapshot(showId: $0.show_id, name: $0.show_name ?? "", posterPath: $0.poster_path, genres: [],
                                                                    totalEpisodes: 0, runtimeMinutes: 60, year: nil), friends: $0.friends) }
        }
    }

    func setFavorites(_ favorites: [DramaSnapshot]) async throws {
        let me = try await uid()
        guard favorites.count <= 4 else { throw BackendError.invalidInput("Pick up to 4 favorites.") }
        try await wrap {
            try await client.from("favorites").delete().eq("user_id", value: me).execute()
            let rows = favorites.enumerated().map { FavoriteRow(user_id: me, position: $0.offset + 1, show_id: $0.element.showId, show_name: $0.element.name, poster_path: $0.element.posterPath) }
            if !rows.isEmpty { try await client.from("favorites").insert(rows, returning: .minimal).execute() }
        }
    }

    private static let commentSelect = "*,author:profiles!comments_author_id_fkey(\(authorColumns))"

    func comments(target: CommentTarget, id: UUID) async throws -> [Comment] {
        try await wrap {
            let rows: [CommentRow] = try await client.from("comments").select(Self.commentSelect).eq("target_type", value: target.rawValue)
                .eq("target_id", value: id).order("created_at").limit(500).execute().value
            return rows.map(\.comment)
        }
    }

    func addComment(target: CommentTarget, id: UUID, body: String) async throws -> Comment {
        let me = try await uid()
        try validatePost(body)
        guard try await hasAcceptedTerms(version: Legal.termsVersion) else { throw BackendError.termsNotAccepted }
        return try await wrap {
            let row: CommentRow = try await client.from("comments")
                .insert(NewComment(target_type: target.rawValue, target_id: id, author_id: me, body: body.trimmingCharacters(in: .whitespacesAndNewlines)))
                .select(Self.commentSelect).single().execute().value
            return row.comment
        }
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
        case .log: table = "log_entries"
        case .list: table = "custom_lists"
        case .comment: table = "comments"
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
