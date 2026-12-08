import Foundation

// MARK: - Catalog (TMDB metadata only; the app never hosts or streams video)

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

    var year: String? { firstAirDate.flatMap { $0.count >= 4 ? String($0.prefix(4)) : nil } }
    var runtimeMinutes: Int { episodeRunTime?.first(where: { $0 > 0 }) ?? 60 }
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

struct CustomList: Codable, Sendable, Hashable, Identifiable {
    var id: UUID
    var name: String
    var emoji: String?
    var items: [DramaSnapshot]
    var createdAt: Date
}

struct EpisodeProgress: Codable, Sendable, Hashable {
    var showId: Int
    var seasonNumber: Int
    var episodeNumber: Int
    var runtimeMinutes: Int
    var watchedAt: Date
}

struct Review: Codable, Sendable, Hashable, Identifiable {
    var id: UUID
    var userId: UUID
    var showId: Int
    var showName: String
    var rating: Int          // 1...10
    var body: String
    var containsSpoilers: Bool
    var createdAt: Date
    var author: PublicProfile?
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

enum ReportTarget: String, Codable, Sendable { case thread, post, review, user }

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
