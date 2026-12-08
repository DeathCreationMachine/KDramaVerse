import Foundation

enum BackendError: Error, LocalizedError, Equatable {
    case notSignedIn
    case profanity
    case termsNotAccepted
    case plusRequired
    case invalidInput(String)
    case server(String)

    var errorDescription: String? {
        switch self {
        case .notSignedIn: "Please sign in first."
        case .profanity: "Your text contains words that aren't allowed in the community. Please edit it and try again."
        case .termsNotAccepted: "Please accept the Community Terms before posting."
        case .plusRequired: "That's a KDramaVerse Plus feature."
        case .invalidInput(let msg): msg
        case .server(let msg): msg
        }
    }
}

struct ProfileUpdate: Sendable, Equatable {
    var username: String?
    var bio: String?
    var nameColor: NameColor?
    var aura: AvatarAura?
    var notifyNewEpisodes: Bool?
}

/// Everything the app stores per user. Two implementations: Supabase (live) and an on-device demo store.
protocol Backend: Sendable {
    var isLive: Bool { get }

    // Auth
    func restoreSession() async -> UUID?
    func signInWithApple(idToken: String, nonce: String) async throws -> UUID
    func signIn(email: String, password: String) async throws -> UUID
    func signUp(email: String, password: String) async throws -> UUID
    func signOut() async throws
    /// Deletes the account and all of its data (App Store Guideline 5.1.1(v)).
    func deleteAccount() async throws

    // Profile
    func myProfile() async throws -> Profile
    func updateProfile(_ update: ProfileUpdate) async throws -> Profile
    func uploadAvatar(_ data: Data, isGIF: Bool) async throws -> Profile
    func removeAvatar() async throws -> Profile
    func profile(id: UUID) async throws -> PublicProfile?
    /// Ask the server to re-check the App Store subscription (sets is_plus + Plus badges server-side).
    func syncPlus(originalTransactionId: UInt64?) async throws

    // Library
    func library() async throws -> [LibraryItem]
    func setStatus(_ status: WatchStatus?, for snapshot: DramaSnapshot) async throws
    /// Public watchlist (plan-to-watch) of any member.
    func watchlist(userId: UUID) async throws -> [DramaSnapshot]

    // Lists
    /// Lists owned by `ownerId` (nil = me). Other members' private lists are never returned.
    func lists(ownerId: UUID?) async throws -> [CustomList]
    func list(id: UUID) async throws -> CustomList?
    func popularLists(showId: Int?) async throws -> [CustomList]
    func saveList(_ draft: ListDraft) async throws -> CustomList
    func deleteList(id: UUID) async throws
    func addToList(id: UUID, snapshot: DramaSnapshot) async throws
    func removeFromList(id: UUID, showId: Int) async throws

    // Progress
    func progress() async throws -> [EpisodeProgress]
    func setWatched(showId: Int, season: Int, episodes: [Int], runtime: Int, watched: Bool) async throws

    // Diary & reviews
    func saveLog(_ draft: LogDraft) async throws -> LogEntry
    func deleteLog(id: UUID) async throws
    /// Diary of a member (nil = me), newest first.
    func diary(userId: UUID?) async throws -> [LogEntry]
    func log(id: UUID) async throws -> LogEntry?
    /// Reviews with text, most liked first. showId nil = popular this week across the app.
    func popularReviews(showId: Int?) async throws -> [LogEntry]
    func friendsReviews(showId: Int) async throws -> [LogEntry]
    func myRating(showId: Int) async throws -> DramaRating?
    func setRating(_ snapshot: DramaSnapshot, rating: Int?, liked: Bool) async throws
    func histogram(showId: Int) async throws -> RatingHistogram
    /// Dramas the member hearted.
    func likedDramas(userId: UUID) async throws -> [DramaSnapshot]
    func likedReviews(userId: UUID) async throws -> [LogEntry]
    func likedLists(userId: UUID) async throws -> [CustomList]

    // Social graph
    func member(userId: UUID) async throws -> MemberSummary
    func setFollowing(userId: UUID, following: Bool) async throws
    func followers(userId: UUID) async throws -> [PublicProfile]
    func following(userId: UUID) async throws -> [PublicProfile]
    func searchMembers(_ query: String) async throws -> [PublicProfile]
    func activity(_ scope: ActivityScope) async throws -> [ActivityItem]
    func trendingWithFriends() async throws -> [TrendingDrama]
    func setFavorites(_ favorites: [DramaSnapshot]) async throws
    func comments(target: CommentTarget, id: UUID) async throws -> [Comment]
    func addComment(target: CommentTarget, id: UUID, body: String) async throws -> Comment

    // Community
    func boards() async throws -> [Board]
    func threads(boardId: String?, showId: Int?) async throws -> [ForumThread]
    func createThread(boardId: String, showId: Int?, showName: String?, title: String, body: String) async throws -> ForumThread
    func posts(threadId: UUID) async throws -> [Post]
    func reply(threadId: UUID, parentPostId: UUID?, body: String) async throws -> Post
    func setLike(target: ReportTarget, id: UUID, liked: Bool) async throws
    func deleteOwn(target: ReportTarget, id: UUID) async throws
    func report(target: ReportTarget, id: UUID, reason: ReportReason, note: String?) async throws
    func block(userId: UUID) async throws
    func unblock(userId: UUID) async throws
    func blockedUsers() async throws -> [PublicProfile]
    func hasAcceptedTerms(version: Int) async throws -> Bool
    func acceptTerms(version: Int) async throws

    // Push
    func registerDevice(token: String, sandbox: Bool) async throws
}

extension Backend {
    /// Shared client-side checks; the server repeats them (RLS + profanity trigger).
    func validatePost(_ text: String, min: Int = 1) throws {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= min else { throw BackendError.invalidInput("Please write a little more.") }
        guard trimmed.count <= 5000 else { throw BackendError.invalidInput("That's too long (5,000 characters max).") }
        if ProfanityFilter.shared.containsProfanity(trimmed) { throw BackendError.profanity }
    }

    static func validateTags(_ tags: [String]) throws -> [String] {
        let clean = tags.map { $0.trimmingCharacters(in: .whitespaces).lowercased() }.filter { !$0.isEmpty }
        var seen = Set<String>()
        let unique = clean.filter { seen.insert($0).inserted }
        guard unique.count <= 10, unique.allSatisfy({ $0.count <= 30 }) else { throw BackendError.invalidInput("Up to 10 tags, 30 characters each.") }
        if unique.contains(where: { ProfanityFilter.shared.containsProfanity($0) }) { throw BackendError.profanity }
        return unique
    }

    static func validUsername(_ name: String) -> Bool {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "_."))
        return (3...20).contains(name.count) && name.unicodeScalars.allSatisfy { allowed.contains($0) }
            && !ProfanityFilter.shared.containsProfanity(name)
    }
}
