import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

enum CatalogSection: String, Sendable, CaseIterable {
    case trending, airing, topRated, movies
    var title: String {
        switch self {
        case .trending: "Trending K-Dramas"
        case .airing: "Airing This Week"
        case .topRated: "All-Time Favorites"
        case .movies: "Korean Movies"
        }
    }
}

protocol DramaService: Sendable {
    var isLive: Bool { get }
    func section(_ section: CatalogSection) async throws -> [Drama]
    func search(_ query: String) async throws -> [Drama]
    func detail(id: Int) async throws -> DramaDetail
    func season(showId: Int, number: Int) async throws -> SeasonDetail
    func byGenre(_ genreId: Int) async throws -> [Drama]
    func byNetwork(_ networkId: Int) async throws -> [Drama]
    func searchPeople(_ query: String) async throws -> [Person]
    func person(id: Int) async throws -> PersonDetail
    var networks: [Network] { get }
}

/// TVmaze returns absolute image URLs, so "paths" in the models are full https URLs.
enum ShowImage {
    static func url(_ path: String?, size: String = "") -> URL? {
        guard let path, path.hasPrefix("https://") || path.hasPrefix("http://") else { return nil }
        return URL(string: path.replacingOccurrences(of: "http://", with: "https://"))
    }
}

/// Provider-neutral genre ids (kept stable so saved lists and the demo catalog keep working).
enum GenreCatalog {
    static let tv: [Int: String] = [
        10759: "Action & Adventure", 16: "Animation", 35: "Comedy", 80: "Crime", 99: "Documentary",
        18: "Drama", 10751: "Family", 10762: "Kids", 9648: "Mystery", 10763: "News", 10764: "Reality",
        10765: "Sci-Fi & Fantasy", 10766: "Soap", 10767: "Talk", 10768: "War & History", 37: "Western",
        10749: "Romance", 53: "Thriller", 27: "Horror", 8001: "Medical", 8002: "Legal", 10402: "Music", 8003: "Sports",
    ]
    /// TVmaze genre name to our id.
    static let byName: [String: Int] = [
        "Drama": 18, "Comedy": 35, "Romance": 10749, "Action": 10759, "Adventure": 10759, "Crime": 80,
        "Fantasy": 10765, "Science-Fiction": 10765, "Supernatural": 10765, "Mystery": 9648, "Thriller": 53,
        "Horror": 27, "Medical": 8001, "Legal": 8002, "Family": 10751, "Children": 10762, "Music": 10402,
        "History": 10768, "War": 10768, "Western": 37, "Anime": 16, "Sports": 8003, "Espionage": 10759,
    ]
    static let browsable: [Genre] = [
        Genre(id: 18, name: "Drama"), Genre(id: 10749, name: "Romance"), Genre(id: 35, name: "Comedy"),
        Genre(id: 10765, name: "Fantasy"), Genre(id: 80, name: "Crime"), Genre(id: 9648, name: "Mystery"),
        Genre(id: 53, name: "Thriller"), Genre(id: 10759, name: "Action"), Genre(id: 10768, name: "Historical"),
        Genre(id: 8001, name: "Medical"),
    ]
    static func ids(_ names: [String]?) -> [Int] {
        var seen = Set<Int>()
        return (names ?? []).compactMap { byName[$0] }.filter { seen.insert($0).inserted }
    }
    static func genres(_ names: [String]?) -> [Genre] {
        var seen = Set<Int>()
        var out: [Genre] = []
        for n in names ?? [] {
            guard let id = byName[n], seen.insert(id).inserted else { continue }
            out.append(Genre(id: id, name: n))
        }
        return out
    }
}

enum KoreanNetworks {
    /// Our own ids; `match` is matched (lowercased, contains) against TVmaze network / web channel names.
    static let all: [(network: Network, match: [String])] = [
        (Network(id: 1, name: "tvN"), ["tvn"]), (Network(id: 2, name: "JTBC"), ["jtbc"]),
        (Network(id: 3, name: "KBS"), ["kbs"]), (Network(id: 4, name: "MBC"), ["mbc"]),
        (Network(id: 5, name: "SBS"), ["sbs"]), (Network(id: 6, name: "Netflix"), ["netflix"]),
        (Network(id: 7, name: "Disney+"), ["disney"]), (Network(id: 8, name: "TVING"), ["tving"]),
        (Network(id: 9, name: "ENA"), ["ena"]), (Network(id: 10, name: "Coupang Play"), ["coupang"]),
        (Network(id: 11, name: "Wavve"), ["wavve"]), (Network(id: 12, name: "OCN"), ["ocn"]),
    ]
    static var networks: [Network] { all.map(\.network) }
    static func matches(_ networkId: Int, name: String?) -> Bool {
        guard let name = name?.lowercased(), let entry = all.first(where: { $0.network.id == networkId }) else { return false }
        if entry.network.id == 9 { return name == "ena" || name.hasPrefix("ena ") }
        return entry.match.contains { name.contains($0) }
    }
}

enum CatalogError: Error, LocalizedError {
    case http(Int)
    var errorDescription: String? {
        switch self {
        case .http(let code): "The show database returned HTTP \(code)."
        }
    }
}

// MARK: - TVmaze wire format

struct TVImage: Decodable, Sendable, Hashable { var medium: String?; var original: String? }
struct TVCountry: Decodable, Sendable, Hashable { var name: String?; var code: String? }
struct TVNetwork: Decodable, Sendable, Hashable { var id: Int?; var name: String?; var country: TVCountry? }
struct TVRating: Decodable, Sendable, Hashable { var average: Double? }

struct TVPerson: Decodable, Sendable, Hashable {
    var id: Int
    var name: String
    var country: TVCountry?
    var birthday: String?
    var image: TVImage?
}
struct TVCharacter: Decodable, Sendable, Hashable { var id: Int?; var name: String? }
struct TVCastEntry: Decodable, Sendable, Hashable { var person: TVPerson; var character: TVCharacter? }
struct TVSeason: Decodable, Sendable, Hashable {
    var id: Int
    var number: Int?
    var name: String?
    var episodeOrder: Int?
    var premiereDate: String?
    var image: TVImage?
}
struct TVEpisode: Decodable, Sendable, Hashable {
    var id: Int
    var name: String?
    var season: Int
    var number: Int?
    var type: String?
    var airdate: String?
    var airstamp: String?
    var runtime: Int?
    var image: TVImage?
    var summary: String?
}
struct TVAka: Decodable, Sendable, Hashable { var name: String?; var country: TVCountry? }
struct TVShowImage: Decodable, Sendable, Hashable {
    struct Res: Decodable, Sendable, Hashable { var url: String? }
    struct Resolutions: Decodable, Sendable, Hashable { var original: Res? }
    var type: String?
    var main: Bool?
    var resolutions: Resolutions?
}

struct TVShow: Decodable, Sendable, Hashable {
    struct Embedded: Decodable, Sendable, Hashable {
        var cast: [TVCastEntry]?
        var seasons: [TVSeason]?
        var images: [TVShowImage]?
        var akas: [TVAka]?
        var previousepisode: TVEpisode?
        var nextepisode: TVEpisode?
    }
    var id: Int
    var name: String
    var type: String?
    var language: String?
    var genres: [String]?
    var status: String?
    var runtime: Int?
    var averageRuntime: Int?
    var premiered: String?
    var ended: String?
    var rating: TVRating?
    var weight: Int?
    var network: TVNetwork?
    var webChannel: TVNetwork?
    var image: TVImage?
    var summary: String?
    var embedded: Embedded?

    enum CodingKeys: String, CodingKey {
        case id, name, type, language, genres, status, runtime, averageRuntime, premiered, ended, rating, weight
        case network, webChannel, image, summary
        case embedded = "_embedded"
    }

    var isKorean: Bool {
        language == "Korean" || network?.country?.code == "KR" || webChannel?.country?.code == "KR"
    }
    var isScripted: Bool { type == nil || type == "Scripted" }
    var networkName: String? { network?.name ?? webChannel?.name }
}

struct TVSearchHit: Decodable, Sendable { var score: Double?; var show: TVShow }
struct TVPersonHit: Decodable, Sendable { var score: Double?; var person: TVPerson }
/// `/schedule` rows carry `show`; `/schedule/web` rows carry `_embedded.show`.
struct TVScheduleItem: Decodable, Sendable {
    struct Embedded: Decodable, Sendable { var show: TVShow? }
    var show: TVShow?
    var embedded: Embedded?
    var resolvedShow: TVShow? { show ?? embedded?.show }
    enum CodingKeys: String, CodingKey { case show; case embedded = "_embedded" }
}
struct TVCastCredit: Decodable, Sendable {
    struct Embedded: Decodable, Sendable { var show: TVShow?; var character: TVCharacter? }
    var embedded: Embedded?
    enum CodingKeys: String, CodingKey { case embedded = "_embedded" }
}

// MARK: - Mapping to app models

enum TVmazeMapper {
    static func plain(_ html: String?) -> String {
        guard var s = html, !s.isEmpty else { return "" }
        s = s.replacingOccurrences(of: "</p>", with: "\n").replacingOccurrences(of: "<br>", with: "\n").replacingOccurrences(of: "<br />", with: "\n")
        var out = ""
        var inTag = false
        for ch in s {
            if ch == "<" { inTag = true } else if ch == ">" { inTag = false } else if !inTag { out.append(ch) }
        }
        for (a, b) in [("&amp;", "&"), ("&quot;", "\""), ("&#39;", "'"), ("&apos;", "'"), ("&nbsp;", " "), ("&lt;", "<"), ("&gt;", ">"), ("&rsquo;", "\u{2019}"), ("&lsquo;", "\u{2018}")] {
            out = out.replacingOccurrences(of: a, with: b)
        }
        let cleaned = out.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.lowercased().hasPrefix("duplicate:") { return "" }
        return cleaned
    }

    static func isDuplicateSummary(_ html: String?) -> Bool {
        guard let html, !html.isEmpty else { return false }
        var out = ""
        var inTag = false
        for ch in html {
            if ch == "<" { inTag = true } else if ch == ">" { inTag = false } else if !inTag { out.append(ch) }
        }
        return out.trimmingCharacters(in: .whitespacesAndNewlines).lowercased().hasPrefix("duplicate:")
    }

    static func languageCode(_ language: String?) -> String? {
        switch language {
        case "Korean": "ko"
        case "English": "en"
        case "Japanese": "ja"
        case "Chinese": "zh"
        case nil: nil
        default: language?.lowercased()
        }
    }

    static func status(_ s: String?) -> String? {
        switch s {
        case "Running": "Returning Series"
        case nil: nil
        default: s
        }
    }

    static func drama(_ s: TVShow) -> Drama {
        Drama(id: s.id, name: s.name, originalName: nil, overview: plain(s.summary), posterPath: s.image?.medium,
              backdropPath: nil, firstAirDate: nonEmpty(s.premiered), voteAverage: s.rating?.average,
              genreIds: GenreCatalog.ids(s.genres), originalLanguage: languageCode(s.language))
    }

    static func nonEmpty(_ s: String?) -> String? {
        guard let s, !s.isEmpty else { return nil }
        return s
    }

    static func episode(_ e: TVEpisode) -> Episode? {
        guard let n = e.number else { return nil }   // specials have no number
        let title = (e.name?.isEmpty == false) ? e.name! : "Episode \(n)"
        let summary = plain(e.summary)
        return Episode(id: e.id, name: title, overview: summary.isEmpty ? nil : summary, episodeNumber: n, seasonNumber: e.season,
                       airDate: nonEmpty(e.airdate), runtime: e.runtime, stillPath: e.image?.medium)
    }

    /// Absolute air time, falling back to the day at 00:00 UTC.
    static func airTime(_ e: Episode, stamp: String?) -> Date? {
        if let stamp, let d = ISO8601DateFormatter().date(from: stamp) { return d }
        return e.airDateValue
    }

    static func detail(_ show: TVShow, episodes eps: [TVEpisode], now: Date = Date()) -> DramaDetail {
        let regular = eps.compactMap { e in episode(e).map { (e, $0) } }
        var last: Episode?
        var next: Episode?
        for (raw, ep) in regular.sorted(by: { ($0.1.seasonNumber, $0.1.episodeNumber) < ($1.1.seasonNumber, $1.1.episodeNumber) }) {
            guard let t = airTime(ep, stamp: raw.airstamp) else { continue }
            if t <= now { last = ep } else if next == nil { next = ep }
        }
        let seasons: [SeasonSummary] = (show.embedded?.seasons ?? []).compactMap { s in
            guard let n = s.number else { return nil }
            let count = regular.filter { $0.1.seasonNumber == n }.count
            let name = (s.name?.isEmpty == false) ? s.name! : "Season \(n)"
            return SeasonSummary(id: s.id, name: name, seasonNumber: n, episodeCount: count > 0 ? count : s.episodeOrder,
                                 airDate: nonEmpty(s.premiereDate), posterPath: s.image?.medium)
        }.sorted { $0.seasonNumber < $1.seasonNumber }
        let cast = castMembers(show.embedded?.cast)
        let aka = koreanTitle(show.embedded?.akas)
        let background = show.embedded?.images?.first { $0.type == "background" && $0.main == true }
            ?? show.embedded?.images?.first { $0.type == "background" }
        let lastDate = regular.compactMap(\.1.airDate).filter { (DateParsing.day($0) ?? .distantFuture) <= now }.max()
        let runtimes = [show.averageRuntime, show.runtime].compactMap { $0 }
        let network = show.network ?? show.webChannel
        return DramaDetail(
            id: show.id, name: show.name, originalName: aka, overview: plain(show.summary), posterPath: show.image?.medium,
            backdropPath: background?.resolutions?.original?.url, firstAirDate: nonEmpty(show.premiered), lastAirDate: lastDate,
            status: status(show.status), numberOfEpisodes: regular.isEmpty ? nil : regular.count,
            numberOfSeasons: seasons.isEmpty ? nil : seasons.count, episodeRunTime: runtimes.isEmpty ? nil : runtimes,
            genres: GenreCatalog.genres(show.genres),
            networks: network.flatMap { n in n.name.map { [Network(id: n.id ?? 0, name: $0)] } },
            seasons: seasons, nextEpisodeToAir: next, lastEpisodeToAir: last,
            credits: Credits(cast: cast), voteAverage: show.rating?.average)
    }

    /// The Hangul title from TVmaze's alternate names, if it has one.
    static func koreanTitle(_ akas: [TVAka]?) -> String? {
        for a in akas ?? [] {
            guard a.country?.code == "KR", let name = a.name else { continue }
            if name.unicodeScalars.contains(where: { $0.value >= 0xAC00 && $0.value <= 0xD7A3 }) { return name }
        }
        return nil
    }

    static func castMembers(_ entries: [TVCastEntry]?) -> [CastMember] {
        var seen = Set<Int>()
        return (entries ?? []).filter { seen.insert($0.person.id).inserted }.map {
            CastMember(id: $0.person.id, name: $0.person.name, character: $0.character?.name, profilePath: $0.person.image?.medium)
        }
    }

    static func season(_ number: Int, showId: Int, episodes eps: [TVEpisode]) -> SeasonDetail {
        let list = eps.filter { $0.season == number }.compactMap(episode).sorted { $0.episodeNumber < $1.episodeNumber }
        return SeasonDetail(id: showId * 100 + number, name: "Season \(number)", seasonNumber: number, episodes: list)
    }

    static func person(_ p: TVPerson, credits: [TVCastCredit]) -> PersonDetail {
        let entries: [PersonCredit] = credits.compactMap { c in
            guard let show = c.embedded?.show else { return nil }
            return PersonCredit(id: show.id, name: show.name, character: c.embedded?.character?.name, posterPath: show.image?.medium,
                                firstAirDate: nonEmpty(show.premiered), originalLanguage: languageCode(show.language), voteAverage: show.rating?.average)
        }
        var bio: [String] = []
        if let b = p.birthday, !b.isEmpty { bio.append("Born \(b)") }
        return PersonDetail(id: p.id, name: p.name, biography: bio.isEmpty ? nil : bio.joined(separator: ". ") + ".",
                            profilePath: p.image?.medium, knownForDepartment: "Acting", placeOfBirth: p.country?.name,
                            tvCredits: PersonCredits(cast: entries))
    }
}

// MARK: - Transport: rate limit + cache

/// TVmaze allows about 20 calls per 10 s per IP. This actor spaces requests (max 16 per 10 s), caches
/// responses in memory and on disk, retries 429/5xx, and serves a stale copy if the network is down.
actor TVmazeTransport {
    static let shared = TVmazeTransport()

    private let session: URLSession
    private let diskDirectory: URL?
    private var sent: [Date] = []
    private var memory: [String: (stored: Date, data: Data)] = [:]
    private let maxPer10s = 16

    init(session: URLSession = .shared, useDisk: Bool = true) {
        self.session = session
        if useDisk, let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first {
            let dir = base.appendingPathComponent("tvmaze", isDirectory: true)
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            diskDirectory = dir
        } else {
            diskDirectory = nil
        }
    }

    static func url(_ path: String, _ query: [(String, String)]) -> URL {
        var comps = URLComponents()
        comps.scheme = "https"
        comps.host = "api.tvmaze.com"
        comps.path = path
        if !query.isEmpty { comps.queryItems = query.map { URLQueryItem(name: $0.0, value: $0.1) } }
        return comps.url!
    }

    private func fileName(_ key: String) -> String {
        var h: UInt64 = 0xcbf29ce484222325
        for b in key.utf8 { h = (h ^ UInt64(b)) &* 0x100000001b3 }
        return String(h, radix: 16) + ".json"
    }

    private func diskRead(_ key: String) -> (Date, Data)? {
        guard let dir = diskDirectory else { return nil }
        let file = dir.appendingPathComponent(fileName(key))
        guard let data = try? Data(contentsOf: file),
              let date = (try? FileManager.default.attributesOfItem(atPath: file.path))?[.modificationDate] as? Date else { return nil }
        return (date, data)
    }

    private func diskWrite(_ key: String, _ data: Data) {
        guard let dir = diskDirectory else { return }
        try? data.write(to: dir.appendingPathComponent(fileName(key)), options: .atomic)
    }

    private func waitForSlot() async {
        while true {
            let now = Date()
            sent.removeAll { now.timeIntervalSince($0) >= 10 }
            if sent.count < maxPer10s { sent.append(now); return }
            let wait = 10 - now.timeIntervalSince(sent[0]) + 0.05
            try? await Task.sleep(nanoseconds: UInt64(max(wait, 0.05) * 1_000_000_000))
        }
    }

    /// Returns the response body, from cache when it is younger than `ttl` seconds.
    func get(_ path: String, query: [(String, String)] = [], ttl: TimeInterval) async throws -> Data {
        let url = Self.url(path, query)
        let key = url.absoluteString
        let now = Date()
        if let hit = memory[key], now.timeIntervalSince(hit.stored) < ttl { return hit.data }
        if let hit = diskRead(key), now.timeIntervalSince(hit.0) < ttl {
            memory[key] = (hit.0, hit.1)
            return hit.1
        }
        var lastError: Error = CatalogError.http(0)
        for attempt in 0..<3 {
            await waitForSlot()
            var request = URLRequest(url: url)
            request.setValue("application/json", forHTTPHeaderField: "Accept")
            request.timeoutInterval = 20
            do {
                let (data, response) = try await session.data(for: request)
                let code = (response as? HTTPURLResponse)?.statusCode ?? 200
                if (200..<300).contains(code) {
                    memory[key] = (Date(), data)
                    diskWrite(key, data)
                    return data
                }
                if code == 404 { throw CatalogError.http(404) }
                lastError = CatalogError.http(code)
                if code == 429 || code >= 500 {
                    try? await Task.sleep(nanoseconds: UInt64(2 + attempt * 2) * 1_000_000_000)
                    continue
                }
                throw lastError
            } catch let error as CatalogError {
                throw error
            } catch {
                lastError = error
                try? await Task.sleep(nanoseconds: 700_000_000)
            }
        }
        // Network trouble: a stale copy beats an error.
        if let stale = memory[key]?.data ?? diskRead(key)?.1 { return stale }
        throw lastError
    }
}

// MARK: - Client

/// Live TVmaze client (https://www.tvmaze.com/api). No API key. Data is CC BY-SA, so the app shows attribution.
/// TVmaze has no "discover" endpoint: Home rails come from a bundled seed of popular Korean dramas
/// (KDramaSeed) plus the live KR / web schedules for "Airing This Week".
struct TVmazeClient: DramaService {
    var transport: TVmazeTransport = .shared
    var isLive: Bool { true }
    var networks: [Network] { KoreanNetworks.networks }

    static func makeDecoder() -> JSONDecoder { JSONDecoder() }

    private func fetch<T: Decodable & Sendable>(_ type: T.Type, _ path: String, _ query: [(String, String)] = [], ttl: TimeInterval) async throws -> T {
        let data = try await transport.get(path, query: query, ttl: ttl)
        return try Self.makeDecoder().decode(T.self, from: data)
    }

    private static let hour: TimeInterval = 3600

    // Rails

    func section(_ section: CatalogSection) async throws -> [Drama] {
        switch section {
        case .trending:
            return Array(KDramaSeed.byPopularity.prefix(30)).map(\.drama)
        case .topRated:
            return Array(KDramaSeed.byRating.prefix(30)).map(\.drama)
        case .airing:
            let live = try await airingThisWeek()
            if !live.isEmpty { return live }
            return KDramaSeed.shows.filter { $0.status == "Running" }.sorted { $0.weight > $1.weight }.prefix(20).map(\.drama)
        case .movies:
            return KoreanMovieSeed.all.map(\.drama)
        }
    }

    /// KR broadcast schedule + the global web schedule (Korean-language only) for yesterday through +5 days.
    func airingThisWeek(now: Date = Date()) async throws -> [Drama] {
        let days = (-1...5).map { DateParsing.dayString(now.addingTimeInterval(Double($0) * 86_400)) }
        let shows: [TVShow] = await withTaskGroup(of: [TVShow].self) { group in
            for day in days {
                group.addTask {
                    let rows = try? await self.fetch([TVScheduleItem].self, "/schedule", [("country", "KR"), ("date", day)], ttl: 3 * Self.hour)
                    return (rows ?? []).compactMap(\.resolvedShow)
                }
                group.addTask {
                    let rows = try? await self.fetch([TVScheduleItem].self, "/schedule/web", [("date", day)], ttl: 3 * Self.hour)
                    return (rows ?? []).compactMap(\.resolvedShow)
                }
            }
            var all: [TVShow] = []
            for await part in group { all += part }
            return all
        }
        var seen = Set<Int>()
        return shows.filter { $0.isKorean && $0.isScripted && !TVmazeMapper.isDuplicateSummary($0.summary) && seen.insert($0.id).inserted }
            .sorted { lhs, rhs in
                let lhsWeight: Int = lhs.weight ?? 0
                let rhsWeight: Int = rhs.weight ?? 0
                if lhsWeight != rhsWeight { return lhsWeight > rhsWeight }
                let lhsRating: Double = lhs.rating?.average ?? 0
                let rhsRating: Double = rhs.rating?.average ?? 0
                return lhsRating > rhsRating
            }
            .map(TVmazeMapper.drama)
    }

    func byGenre(_ genreId: Int) async throws -> [Drama] {
        let dramas = KDramaSeed.byPopularity.filter { $0.genreIds.contains(genreId) }.map(\.drama)
        let movies = KoreanMovieSeed.all.filter { $0.genreIds.contains(genreId) }.map(\.drama)
        return dramas + movies
    }

    func byNetwork(_ networkId: Int) async throws -> [Drama] {
        KDramaSeed.byPopularity.filter { KoreanNetworks.matches(networkId, name: $0.network) }.map(\.drama)
    }

    // Search

    func search(_ query: String) async throws -> [Drama] {
        let trimmed = query.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return [] }
        async let dramaTask: [Drama] = {
            let hits = (try? await self.fetch([TVSearchHit].self, "/search/shows", [("q", trimmed)], ttl: Self.hour)) ?? []
            return hits.map(\.show)
                .filter { $0.isKorean && $0.isScripted && !TVmazeMapper.isDuplicateSummary($0.summary) }
                .map(TVmazeMapper.drama)
        }()
        async let movieTask: [Drama] = KoreanMovieService.shared.search(trimmed)
        let (dramas, movies) = await (dramaTask, movieTask)
        var seen = Set<Int>()
        return (dramas + movies).filter { seen.insert($0.id).inserted }
    }

    func searchPeople(_ query: String) async throws -> [Person] {
        let trimmed = query.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return [] }
        let hits = try await fetch([TVPersonHit].self, "/search/people", [("q", trimmed)], ttl: Self.hour)
        let korean = hits.map(\.person).filter { $0.country?.code == "KR" || $0.country == nil }
        return korean.map { Person(id: $0.id, name: $0.name, profilePath: $0.image?.medium, knownForDepartment: "Acting") }
    }

    // Details

    func detail(id: Int) async throws -> DramaDetail {
        if KoreanMovieID.isMovie(id) {
            return try await KoreanMovieService.shared.detail(id: id)
        }
        async let showTask = fetch(TVShow.self, "/shows/\(id)",
                                   [("embed[]", "cast"), ("embed[]", "seasons"), ("embed[]", "images"), ("embed[]", "akas")], ttl: 6 * Self.hour)
        async let episodesTask = episodes(showId: id)
        let (show, eps) = try await (showTask, episodesTask)
        return TVmazeMapper.detail(show, episodes: eps)
    }

    func episodes(showId: Int) async throws -> [TVEpisode] {
        try await fetch([TVEpisode].self, "/shows/\(showId)/episodes", ttl: 6 * Self.hour)
    }

    func season(showId: Int, number: Int) async throws -> SeasonDetail {
        if KoreanMovieID.isMovie(showId) {
            return SeasonDetail(id: showId, name: "Film", seasonNumber: 0, episodes: [])
        }
        return TVmazeMapper.season(number, showId: showId, episodes: try await episodes(showId: showId))
    }

    func person(id: Int) async throws -> PersonDetail {
        async let personTask = fetch(TVPerson.self, "/people/\(id)", ttl: 24 * Self.hour)
        async let creditsTask = fetch([TVCastCredit].self, "/people/\(id)/castcredits", [("embed[]", "show"), ("embed[]", "character")], ttl: 24 * Self.hour)
        let (p, credits) = try await (personTask, creditsTask)
        return TVmazeMapper.person(p, credits: credits)
    }
}
