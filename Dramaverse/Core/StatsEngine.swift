import Foundation

struct GenreSlice: Sendable, Hashable, Identifiable {
    var genre: String
    var minutes: Int
    var id: String { genre }
}

struct MonthBucket: Sendable, Hashable, Identifiable {
    var month: Int        // 1...12
    var episodes: Int
    var minutes: Int
    var id: Int { month }
    var label: String { ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"][month - 1] }
}

struct RatingBucket: Sendable, Hashable, Identifiable {
    var rating: Int
    var count: Int
    var id: Int { rating }
}

struct WatchStats: Sendable, Hashable {
    var episodesWatched: Int
    var minutesWatched: Int
    var completed: Int
    var watching: Int
    var planned: Int
    var dropped: Int
    var reviews: Int
    var averageRating: Double?
    var genres: [GenreSlice]
    var ratings: [RatingBucket]
    var year: Int
    var months: [MonthBucket]
    var yearEpisodes: Int
    var yearMinutes: Int
    var topShowThisYear: String?

    var hoursWatched: Double { Double(minutesWatched) / 60 }
    var topGenre: String? { genres.first?.genre }
}

enum StatsEngine {
    static func compute(library: [LibraryItem], progress: [EpisodeProgress], reviews: [Review],
                        year: Int = Calendar(identifier: .gregorian).component(.year, from: Date())) -> WatchStats {
        let snapshots = Dictionary(library.map { ($0.showId, $0.snapshot) }, uniquingKeysWith: { a, _ in a })
        let minutes = progress.reduce(0) { $0 + max($1.runtimeMinutes, 0) }

        var genreMinutes: [String: Int] = [:]
        for p in progress {
            for g in snapshots[p.showId]?.genres ?? [] { genreMinutes[g, default: 0] += p.runtimeMinutes }
        }
        if genreMinutes.isEmpty {   // nothing logged yet: fall back to library composition
            for item in library { for g in item.snapshot.genres { genreMinutes[g, default: 0] += item.snapshot.runtimeMinutes } }
        }
        let genres = genreMinutes.map { GenreSlice(genre: $0.key, minutes: $0.value) }
            .sorted { $0.minutes == $1.minutes ? $0.genre < $1.genre : $0.minutes > $1.minutes }

        let ratingCounts = Dictionary(grouping: reviews, by: \.rating).mapValues(\.count)
        let ratings = (1...10).map { RatingBucket(rating: $0, count: ratingCounts[$0] ?? 0) }
        let avg = reviews.isEmpty ? nil : Double(reviews.reduce(0) { $0 + $1.rating }) / Double(reviews.count)

        let cal = Calendar(identifier: .gregorian)
        let thisYear = progress.filter { cal.component(.year, from: $0.watchedAt) == year }
        var months = (1...12).map { MonthBucket(month: $0, episodes: 0, minutes: 0) }
        var perShow: [Int: Int] = [:]
        for p in thisYear {
            let m = cal.component(.month, from: p.watchedAt)
            months[m - 1].episodes += 1
            months[m - 1].minutes += p.runtimeMinutes
            perShow[p.showId, default: 0] += 1
        }
        let topShow = perShow.max { $0.value == $1.value ? $0.key > $1.key : $0.value < $1.value }.flatMap { snapshots[$0.key]?.name }

        func count(_ s: WatchStatus) -> Int { library.filter { $0.status == s }.count }
        return WatchStats(
            episodesWatched: progress.count, minutesWatched: minutes,
            completed: count(.completed), watching: count(.watching), planned: count(.planToWatch), dropped: count(.dropped),
            reviews: reviews.count, averageRating: avg, genres: genres, ratings: ratings,
            year: year, months: months, yearEpisodes: thisYear.count,
            yearMinutes: thisYear.reduce(0) { $0 + $1.runtimeMinutes }, topShowThisYear: topShow)
    }
}

struct BadgeInfo: Sendable, Hashable, Identifiable {
    var id: String
    var title: String
    var detail: String
    var symbol: String
    var plusOnly: Bool
}

enum BadgeCatalog {
    static let all: [BadgeInfo] = [
        BadgeInfo(id: "first_review", title: "First Take", detail: "Wrote your first review", symbol: "pencil.and.scribble", plusOnly: false),
        BadgeInfo(id: "critic", title: "Critic's Circle", detail: "Wrote 10 reviews", symbol: "star.bubble.fill", plusOnly: false),
        BadgeInfo(id: "marathoner", title: "Marathoner", detail: "Watched 100 episodes", symbol: "figure.run", plusOnly: false),
        BadgeInfo(id: "completionist", title: "Completionist", detail: "Completed 10 dramas", symbol: "checkmark.seal.fill", plusOnly: false),
        BadgeInfo(id: "plus_member", title: "Plus Member", detail: "KDramaVerse Plus subscriber", symbol: "crown.fill", plusOnly: true),
        BadgeInfo(id: "golden_hanbok", title: "Golden Hanbok", detail: "Exclusive Plus badge", symbol: "sparkles", plusOnly: true),
        BadgeInfo(id: "moonlit_heart", title: "Moonlit Heart", detail: "Exclusive Plus badge", symbol: "moon.stars.fill", plusOnly: true),
    ]

    static func info(_ id: String) -> BadgeInfo? { all.first { $0.id == id } }

    /// Same rules as the `award_badges` SQL function.
    static func earned(stats: WatchStats, isPlus: Bool) -> [String] {
        var ids: [String] = []
        if stats.reviews >= 1 { ids.append("first_review") }
        if stats.reviews >= 10 { ids.append("critic") }
        if stats.episodesWatched >= 100 { ids.append("marathoner") }
        if stats.completed >= 10 { ids.append("completionist") }
        if isPlus { ids += ["plus_member", "golden_hanbok", "moonlit_heart"] }
        return ids
    }
}
