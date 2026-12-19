import Foundation

// MARK: - Catalog (TVmaze metadata only; the app never hosts or streams video)

enum MediaType: String, Codable, Sendable, Hashable {
    case drama
    case movie
}

/// Safe ID namespace for Korean movies that fits inside PostgreSQL integer (int4, max 2,147,483,647)
/// and never collides with TVmaze show IDs (< 200,000).
enum KoreanMovieID {
    static let offset = 500_000_000
    static let span = 1_000_000_000

    static func isMovie(_ showId: Int) -> Bool {
        showId >= offset
    }

    static func id(imdbNumeric: Int) -> Int {
        offset + (abs(imdbNumeric) % span)
    }

    static func imdbTag(from showId: Int) -> String? {
        guard isMovie(showId) else { return nil }
        let num = showId - offset
        return String(format: "tt%07d", num)
    }
}

struct Drama: Codable, Sendable, Hashable, Identifiable {
    var id: Int
    var name: String
    var originalName: String?
    var overview: String
    var posterPath: String?
    var backdropPath: String?
    var firstAirDate: String?
    var voteAverage: Double?
    var genreIds: [Int]?
    var originalLanguage: String?
    var mediaType: MediaType? = nil
    var director: String? = nil
    var runtimeMinutes: Int? = nil

    var isMovie: Bool { mediaType == .movie || KoreanMovieID.isMovie(id) }
    var year: String? { firstAirDate.flatMap { $0.count >= 4 ? String($0.prefix(4)) : nil } }
}

struct Genre: Codable, Sendable, Hashable, Identifiable {
    var id: Int
    var name: String
}

struct CastMember: Codable, Sendable, Hashable, Identifiable {
    var id: Int
    var name: String
    var character: String?
    var profilePath: String?
}

struct Credits: Codable, Sendable, Hashable {
    var cast: [CastMember]
}

struct Network: Codable, Sendable, Hashable, Identifiable {
    var id: Int
    var name: String
}

struct SeasonSummary: Codable, Sendable, Hashable, Identifiable {
    var id: Int
    var name: String
    var seasonNumber: Int
    var episodeCount: Int?
    var airDate: String?
    var posterPath: String?
}

struct Episode: Codable, Sendable, Hashable, Identifiable {
    var id: Int
    var name: String
    var overview: String?
    var episodeNumber: Int
    var seasonNumber: Int
    var airDate: String?
    var runtime: Int?
    var stillPath: String?

    var airDateValue: Date? { airDate.flatMap(DateParsing.day) }
    var hasAired: Bool { airDateValue.map { $0 <= Date() } ?? false }
}

struct SeasonDetail: Codable, Sendable, Hashable, Identifiable {
    var id: Int
    var name: String
    var seasonNumber: Int
    var episodes: [Episode]
}

struct DramaDetail: Codable, Sendable, Hashable, Identifiable {
    var id: Int
    var name: String
    var originalName: String?
    var overview: String
    var posterPath: String?
    var backdropPath: String?
    var firstAirDate: String?
    var lastAirDate: String?
    var status: String?
    var numberOfEpisodes: Int?
    var numberOfSeasons: Int?
    var episodeRunTime: [Int]?
    var genres: [Genre]
    var networks: [Network]?
    var seasons: [SeasonSummary]?
    var nextEpisodeToAir: Episode?
    var lastEpisodeToAir: Episode?
    var credits: Credits?
    var voteAverage: Double?
    var mediaType: MediaType? = nil
    var director: String? = nil

    var isMovie: Bool { mediaType == .movie || KoreanMovieID.isMovie(id) }
    var year: String? { firstAirDate.flatMap { $0.count >= 4 ? String($0.prefix(4)) : nil } }
    var runtimeMinutes: Int { episodeRunTime?.first(where: { $0 > 0 }) ?? (isMovie ? 120 : 60) }
    var realSeasons: [SeasonSummary] { (seasons ?? []).filter { $0.seasonNumber > 0 } }

    var snapshot: DramaSnapshot {
        DramaSnapshot(showId: id, name: name, posterPath: posterPath, genres: genres.map(\.name),
                      totalEpisodes: numberOfEpisodes ?? 0, runtimeMinutes: runtimeMinutes, year: year)
    }
}

struct PagedResults<T: Codable & Sendable>: Codable, Sendable {
    var page: Int
    var results: [T]
    var totalPages: Int?
}

enum DateParsing {
    static func day(_ s: String) -> Date? {
        guard s.count >= 10 else { return nil }
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "UTC")
        f.dateFormat = "yyyy-MM-dd"
        return f.date(from: String(s.prefix(10)))
    }

    /// Calendar day in the user's own time zone (diary dates).
    static func localDay(_ s: String) -> Date? {
        guard s.count >= 10 else { return nil }
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f.date(from: String(s.prefix(10))).map { $0.addingTimeInterval(12 * 3600) }   // midday: safe across DST
    }

    static func localDayString(_ d: Date) -> String {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: d)
    }

    static func dayString(_ d: Date) -> String {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "UTC")
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: d)
    }
}

// MARK: - User data

/// The small piece of show metadata we keep with a user's library so lists and stats work offline.
struct DramaSnapshot: Codable, Sendable, Hashable {
    var showId: Int
    var name: String
    var posterPath: String?
    var genres: [String]
    var totalEpisodes: Int
    var runtimeMinutes: Int
    var year: String?

    var isMovie: Bool { KoreanMovieID.isMovie(showId) }
}

enum WatchStatus: String, Codable, Sendable, CaseIterable, Identifiable {
    case watching, planToWatch = "plan_to_watch", completed, dropped
    var id: String { rawValue }
    var title: String {
        switch self {
        case .watching: "Watching"
        case .planToWatch: "Plan to Watch"
        case .completed: "Completed"
        case .dropped: "Dropped"
        }
    }
    var symbol: String {
        switch self {
        case .watching: "play.circle.fill"
        case .planToWatch: "bookmark.fill"
        case .completed: "checkmark.seal.fill"
        case .dropped: "xmark.circle.fill"
        }
    }
}

struct LibraryItem: Codable, Sendable, Hashable, Identifiable {
    var showId: Int
    var status: WatchStatus
    var snapshot: DramaSnapshot
    var updatedAt: Date
    var id: Int { showId }
}

struct ListEntry: Codable, Sendable, Hashable, Identifiable {
    var snapshot: DramaSnapshot
    var position: Int
    var note: String
    var id: Int { snapshot.showId }
}

struct CustomList: Codable, Sendable, Hashable, Identifiable {
    var id: UUID
    var ownerId: UUID
    var name: String
    var emoji: String?
    var description: String
    var ranked: Bool
    var isPublic: Bool
    var entries: [ListEntry]
    var createdAt: Date
    var likeCount: Int = 0
    var commentCount: Int = 0
    var likedByMe: Bool = false
    var owner: PublicProfile? = nil

    var items: [DramaSnapshot] { entries.sorted { $0.position < $1.position }.map(\.snapshot) }
    var sortedEntries: [ListEntry] { entries.sorted { $0.position < $1.position } }
}

struct ListDraft: Sendable, Hashable {
    var id: UUID?
    var name: String
    var emoji: String?
    var description: String
    var ranked: Bool
    var isPublic: Bool
    var entries: [ListEntry]
}

struct EpisodeProgress: Codable, Sendable, Hashable {
    var showId: Int
    var seasonNumber: Int
    var episodeNumber: Int
    var runtimeMinutes: Int
    var watchedAt: Date
}

/// One diary entry: a watch of the whole series or a single episode.
/// `rating` is in half-stars (1...10 = 0.5...5 stars), nil = no rating.
struct LogEntry: Codable, Sendable, Hashable, Identifiable {
    var id: UUID
    var userId: UUID
    var showId: Int
    var showName: String
    var posterPath: String?
    var seasonNumber: Int?
    var episodeNumber: Int?
    var watchedOn: Date
    var rating: Int?
    var liked: Bool
    var rewatch: Bool
    var review: String
    var containsSpoilers: Bool
    var tags: [String]
    var createdAt: Date
    var likeCount: Int = 0
    var commentCount: Int = 0
    var likedByMe: Bool = false
    var author: PublicProfile? = nil

    var hasReview: Bool { !review.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    var isEpisode: Bool { episodeNumber != nil }
    var scopeLabel: String? {
        guard let e = episodeNumber else { return nil }
        return "S\(seasonNumber ?? 1) · E\(e)"
    }
}

struct LogDraft: Sendable, Hashable {
    var id: UUID?
    var snapshot: DramaSnapshot
    var seasonNumber: Int?
    var episodeNumber: Int?
    var watchedOn: Date
    var rating: Int?
    var liked: Bool
    var rewatch: Bool
    var review: String
    var containsSpoilers: Bool
    var tags: [String]
}

/// A member's current rating/like for a drama (independent of individual diary entries).
struct DramaRating: Codable, Sendable, Hashable {
    var showId: Int
    var rating: Int?
    var liked: Bool
}

struct RatingHistogram: Codable, Sendable, Hashable {
    var counts: [Int]           // index 0 = 0.5 star ... index 9 = 5 stars
    var likes: Int
    var watched: Int
    var total: Int { counts.reduce(0, +) }
    var average: Double? {
        guard total > 0 else { return nil }
        return Double(counts.enumerated().reduce(0) { $0 + ($1.offset + 1) * $1.element }) / Double(total) / 2
    }
    static let empty = RatingHistogram(counts: Array(repeating: 0, count: 10), likes: 0, watched: 0)
}

enum CommentTarget: String, Codable, Sendable { case log, list }

struct Comment: Codable, Sendable, Hashable, Identifiable {
    var id: UUID
    var targetType: CommentTarget
    var targetId: UUID
    var authorId: UUID
    var body: String
    var createdAt: Date
    var author: PublicProfile? = nil
}

enum ActivityKind: String, Codable, Sendable {
    case logged, reviewed, likedLog = "liked_log", likedList = "liked_list", createdList = "created_list"
    case followed, commented, likedShow = "liked_show"
}

struct ActivityItem: Codable, Sendable, Hashable, Identifiable {
    var id: UUID
    var actorId: UUID
    var kind: ActivityKind
    var subjectUserId: UUID?
    var showId: Int?
    var showName: String?
    var posterPath: String?
    var rating: Int?
    var targetId: UUID?
    var targetTitle: String?
    var createdAt: Date
    var actor: PublicProfile? = nil
    var subject: PublicProfile? = nil
}

enum ActivityScope: String, CaseIterable, Sendable, Identifiable {
    case friends, you, incoming
    var id: String { rawValue }
    var title: String {
        switch self {
        case .friends: "Friends"
        case .you: "You"
        case .incoming: "Incoming"
        }
    }
}

struct MemberSummary: Sendable, Hashable {
    var profile: PublicProfile
    var bio: String
    var followers: Int
    var following: Int
    var isFollowing: Bool
    var dramasWatched: Int
    var thisYear: Int
    var listCount: Int
    var favorites: [DramaSnapshot]
}

struct TrendingDrama: Sendable, Hashable, Identifiable {
    var snapshot: DramaSnapshot
    var friends: Int
    var id: Int { snapshot.showId }
}

// MARK: - People (TVmaze)

struct Person: Codable, Sendable, Hashable, Identifiable {
    var id: Int
    var name: String
    var profilePath: String?
    var knownForDepartment: String?
}

struct PersonCredit: Codable, Sendable, Hashable, Identifiable {
    var id: Int
    var name: String?
    var character: String?
    var posterPath: String?
    var firstAirDate: String?
    var originalLanguage: String?
    var voteAverage: Double?
    var drama: Drama {
        Drama(id: id, name: name ?? "", originalName: nil, overview: "", posterPath: posterPath, backdropPath: nil,
              firstAirDate: firstAirDate, voteAverage: voteAverage, genreIds: nil, originalLanguage: originalLanguage)
    }
}

struct PersonCredits: Codable, Sendable, Hashable { var cast: [PersonCredit] }

struct PersonDetail: Codable, Sendable, Hashable, Identifiable {
    var id: Int
    var name: String
    var biography: String?
    var profilePath: String?
    var knownForDepartment: String?
    var placeOfBirth: String?
    var tvCredits: PersonCredits?
    /// Korean-language series only, most popular first.
    var dramas: [Drama] {
        var seen = Set<Int>()
        return (tvCredits?.cast ?? []).filter { $0.originalLanguage == nil || $0.originalLanguage == "ko" }
            .sorted { ($0.voteAverage ?? 0) > ($1.voteAverage ?? 0) }
            .filter { seen.insert($0.id).inserted }.map(\.drama)
    }
}

enum Stars {
    /// "★★★½" for rating10 = 7.
    static func text(_ rating10: Int?) -> String {
        guard let r = rating10, r > 0 else { return "" }
        return String(repeating: "★", count: r / 2) + (r % 2 == 1 ? "½" : "")
    }
    static func label(_ rating10: Int?) -> String {
        guard let r = rating10, r > 0 else { return "No rating" }
        let v = Double(r) / 2
        return v == v.rounded() ? "\(Int(v)) star\(r == 2 ? "" : "s")" : String(format: "%.1f stars", v)
    }
}

enum NameColor: String, Codable, Sendable, CaseIterable, Identifiable {
    case standard, rose, gold, lavender, mint, sky, coral, aurora
    var id: String { rawValue }
    var hex: String {
        switch self {
        case .standard: "F5EEF8"
        case .rose: "FF5C8A"
        case .gold: "F2C17D"
        case .lavender: "C9A7FF"
        case .mint: "7EE3C4"
        case .sky: "7CC8FF"
        case .coral: "FF8A6B"
        case .aurora: "FF7AD9"
        }
    }
    var isPremium: Bool { self != .standard }
}

/// Built-in animated avatar frames ("auras"). Animated ones are a Plus perk.
enum AvatarAura: String, Codable, Sendable, CaseIterable, Identifiable {
    case none, petals, moonlight, neonHeart, starfall
    var id: String { rawValue }
    var title: String {
        switch self {
        case .none: "None"
        case .petals: "Cherry Petals"
        case .moonlight: "Moonlight"
        case .neonHeart: "Neon Heart"
        case .starfall: "Starfall"
        }
    }
    var isPremium: Bool { self != .none }
}

struct PublicProfile: Codable, Sendable, Hashable, Identifiable {
    var id: UUID
    var username: String
    var avatarURL: String?
    var avatarIsGIF: Bool
    var aura: AvatarAura
    var nameColor: NameColor
    var isPlus: Bool
    var badges: [String]
}

struct Profile: Codable, Sendable, Hashable, Identifiable {
    var id: UUID
    var username: String
    var bio: String
    var avatarURL: String?
    var avatarIsGIF: Bool
    var aura: AvatarAura
    var nameColor: NameColor
    var isPlus: Bool
    var badges: [String]
    var notifyNewEpisodes: Bool
    var createdAt: Date

    var publicProfile: PublicProfile {
        PublicProfile(id: id, username: username, avatarURL: avatarURL, avatarIsGIF: avatarIsGIF,
                      aura: aura, nameColor: nameColor, isPlus: isPlus, badges: badges)
    }
}

// MARK: - Community

struct Board: Codable, Sendable, Hashable, Identifiable {
    var id: String
    var title: String
    var subtitle: String
    var symbol: String
    var sort: Int
}

struct ForumThread: Codable, Sendable, Hashable, Identifiable {
    var id: UUID
    var boardId: String
    var showId: Int?
    var showName: String?
    var authorId: UUID
    var title: String
    var body: String
    var createdAt: Date
    var replyCount: Int
    var likeCount: Int
    var likedByMe: Bool
    var author: PublicProfile?
}

struct Post: Codable, Sendable, Hashable, Identifiable {
    var id: UUID
    var threadId: UUID
    var authorId: UUID
    var parentPostId: UUID?
    var body: String
    var createdAt: Date
    var likeCount: Int
    var likedByMe: Bool
    var author: PublicProfile?
}

enum ReportTarget: String, Codable, Sendable { case thread, post, log, list, comment, user }

enum ReportReason: String, Codable, Sendable, CaseIterable, Identifiable {
    case spam, harassment, hate, sexual, spoilers, other
    var id: String { rawValue }
    var title: String {
        switch self {
        case .spam: "Spam or scam"
        case .harassment: "Harassment or bullying"
        case .hate: "Hate speech"
        case .sexual: "Sexual or violent content"
        case .spoilers: "Unmarked spoilers"
        case .other: "Something else"
        }
    }
}

enum Legal {
    /// Bump when docs/terms.md changes; users must re-accept before posting.
    static let termsVersion = 1
}
