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

struct DiaryMonth: Sendable, Hashable, Identifiable {
    var key: String
    var entries: [LogEntry]
    var id: String { key }
}

struct TagCount: Sendable, Hashable, Identifiable {
    var tag: String
    var count: Int
    var id: String { tag }
}

struct WeekdayCount: Sendable, Hashable, Identifiable {
    var weekday: Int      // 1 = Sunday
    var count: Int
    var id: Int { weekday }
    var label: String { ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"][weekday - 1] }
}

struct RatedShow: Sendable, Hashable, Identifiable {
    var showId: Int
    var name: String
    var rating: Int
    var id: Int { showId }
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
    // Year in Review (Plus)
    var yearLogs: Int = 0
    var yearDramas: Int = 0
    var yearReviews: Int = 0
    var yearLikes: Int = 0
    var yearRewatches: Int = 0
    var yearAverage: Double? = nil
    var topTags: [TagCount] = []
    var weekdays: [WeekdayCount] = []
    var highestRated: [RatedShow] = []
    var longestStreak: Int = 0
    var diaryMonths: [MonthBucket] = []

    var hoursWatched: Double { Double(minutesWatched) / 60 }
    var topGenre: String? { genres.first?.genre }
    var busiestWeekday: String? { weekdays.max { $0.count < $1.count }.flatMap { $0.count > 0 ? $0.label : nil } }
}

enum StatsEngine {
    /// `ratings` are the member's per-drama ratings (1...10 half-stars); `logs` their diary.
    static func compute(library: [LibraryItem], progress: [EpisodeProgress], logs: [LogEntry], ratings: [DramaRating] = [],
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

        // Ratings: prefer explicit per-drama ratings, else the latest rated whole-series log per drama.
        var perShowRating: [Int: Int] = [:]
        for l in logs.sorted(by: { $0.watchedOn < $1.watchedOn }) where l.episodeNumber == nil { if let r = l.rating { perShowRating[l.showId] = r } }
        for r in ratings { if let v = r.rating { perShowRating[r.showId] = v } }
        let values = Array(perShowRating.values)
        let ratingCounts = Dictionary(grouping: values, by: { $0 }).mapValues(\.count)
        let buckets = (1...10).map { RatingBucket(rating: $0, count: ratingCounts[$0] ?? 0) }
        let avg = values.isEmpty ? nil : Double(values.reduce(0, +)) / Double(values.count) / 2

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
        let names = Dictionary(logs.map { ($0.showId, $0.showName) }, uniquingKeysWith: { a, _ in a })
        let topShow = perShow.max { $0.value == $1.value ? $0.key > $1.key : $0.value < $1.value }
            .flatMap { snapshots[$0.key]?.name ?? names[$0.key] }

        // Year in Review from the diary.
        let yLogs = logs.filter { cal.component(.year, from: $0.watchedOn) == year }
        var tagCounts: [String: Int] = [:]
        for l in yLogs { for t in l.tags { tagCounts[t, default: 0] += 1 } }
        var weekdays = (1...7).map { WeekdayCount(weekday: $0, count: 0) }
        var diaryMonths = (1...12).map { MonthBucket(month: $0, episodes: 0, minutes: 0) }
        for l in yLogs {
            weekdays[cal.component(.weekday, from: l.watchedOn) - 1].count += 1
            diaryMonths[cal.component(.month, from: l.watchedOn) - 1].episodes += 1
        }
        var bestByShow: [Int: RatedShow] = [:]
        for l in yLogs { if let r = l.rating, r > (bestByShow[l.showId]?.rating ?? 0) { bestByShow[l.showId] = RatedShow(showId: l.showId, name: l.showName, rating: r) } }
        let yRated = yLogs.compactMap(\.rating)
        let days = Set(yLogs.map { cal.startOfDay(for: $0.watchedOn) } + thisYear.map { cal.startOfDay(for: $0.watchedAt) }).sorted()
        var streak = days.isEmpty ? 0 : 1, best = streak
        for (a, b) in zip(days, days.dropFirst()) {
            streak = cal.dateComponents([.day], from: a, to: b).day == 1 ? streak + 1 : 1
            best = max(best, streak)
        }

        func count(_ s: WatchStatus) -> Int { library.filter { $0.status == s }.count }
        let reviewCount: Int = logs.filter(\.hasReview).count
        let yearMinutes: Int = thisYear.reduce(0) { $0 + $1.runtimeMinutes }
        let yearDramas: Int = Set(yLogs.map(\.showId)).count
        let yearReviews: Int = yLogs.filter(\.hasReview).count
        let yearLikes: Int = yLogs.filter(\.liked).count
        let yearRewatches: Int = yLogs.filter(\.rewatch).count
        var yearAverage: Double? = nil
        if !yRated.isEmpty { yearAverage = Double(yRated.reduce(0, +)) / Double(yRated.count) / 2 }
        let tagList: [TagCount] = tagCounts.map { TagCount(tag: $0.key, count: $0.value) }
        let topTags: [TagCount] = Array(tagList.sorted { $0.count == $1.count ? $0.tag < $1.tag : $0.count > $1.count }.prefix(6))
        let rated: [RatedShow] = Array(bestByShow.values)
        let highest: [RatedShow] = Array(rated.sorted { $0.rating == $1.rating ? $0.name < $1.name : $0.rating > $1.rating }.prefix(5))
        return WatchStats(
            episodesWatched: progress.count, minutesWatched: minutes,
            completed: count(.completed), watching: count(.watching), planned: count(.planToWatch), dropped: count(.dropped),
            reviews: reviewCount, averageRating: avg, genres: genres, ratings: buckets,
            year: year, months: months, yearEpisodes: thisYear.count,
            yearMinutes: yearMinutes, topShowThisYear: topShow,
            yearLogs: yLogs.count, yearDramas: yearDramas, yearReviews: yearReviews,
            yearLikes: yearLikes, yearRewatches: yearRewatches,
            yearAverage: yearAverage,
            topTags: topTags,
            weekdays: weekdays,
            highestRated: highest,
            longestStreak: best, diaryMonths: diaryMonths)
    }

    /// Diary grouped by month ("December 2026"), newest first.
    static func groupedByMonth(_ logs: [LogEntry]) -> [DiaryMonth] {
        let cal = Calendar(identifier: .gregorian)
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "MMMM yyyy"
        let sorted = logs.sorted { $0.watchedOn > $1.watchedOn }
        var out: [DiaryMonth] = []
        for l in sorted {
            let comps = cal.dateComponents([.year, .month], from: l.watchedOn)
            let key = f.string(from: cal.date(from: comps) ?? l.watchedOn)
            if out.last?.key == key { out[out.count - 1].entries.append(l) } else { out.append(DiaryMonth(key: key, entries: [l])) }
        }
        return out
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
        BadgeInfo(id: "first_log", title: "Dear Diary", detail: "Logged your first drama", symbol: "book.closed.fill", plusOnly: false),
        BadgeInfo(id: "first_review", title: "First Take", detail: "Wrote your first review", symbol: "pencil.and.scribble", plusOnly: false),
        BadgeInfo(id: "critic", title: "Critic's Circle", detail: "Wrote 10 reviews", symbol: "star.bubble.fill", plusOnly: false),
        BadgeInfo(id: "marathoner", title: "Marathoner", detail: "Watched 100 episodes", symbol: "figure.run", plusOnly: false),
        BadgeInfo(id: "completionist", title: "Completionist", detail: "Completed 10 dramas", symbol: "checkmark.seal.fill", plusOnly: false),
        BadgeInfo(id: "social_butterfly", title: "Social Butterfly", detail: "Followed by 10 members", symbol: "person.3.fill", plusOnly: false),
        BadgeInfo(id: "curator", title: "Curator", detail: "Made 3 public lists", symbol: "list.star", plusOnly: false),
        BadgeInfo(id: "plus_member", title: "Plus Member", detail: "KDramaVerse Plus subscriber", symbol: "crown.fill", plusOnly: true),
        BadgeInfo(id: "golden_hanbok", title: "Golden Hanbok", detail: "Exclusive Plus badge", symbol: "sparkles", plusOnly: true),
        BadgeInfo(id: "moonlit_heart", title: "Moonlit Heart", detail: "Exclusive Plus badge", symbol: "moon.stars.fill", plusOnly: true),
    ]

    static func info(_ id: String) -> BadgeInfo? { all.first { $0.id == id } }

    /// Same rules as the `award_badges` SQL function.
    static func earned(stats: WatchStats, isPlus: Bool, logCount: Int = 0, followers: Int = 0, publicLists: Int = 0) -> [String] {
        var ids: [String] = []
        if logCount >= 1 { ids.append("first_log") }
        if followers >= 10 { ids.append("social_butterfly") }
        if publicLists >= 3 { ids.append("curator") }
        if stats.reviews >= 1 { ids.append("first_review") }
        if stats.reviews >= 10 { ids.append("critic") }
        if stats.episodesWatched >= 100 { ids.append("marathoner") }
        if stats.completed >= 10 { ids.append("completionist") }
        if isPlus { ids += ["plus_member", "golden_hanbok", "moonlit_heart"] }
        return ids
    }
}
