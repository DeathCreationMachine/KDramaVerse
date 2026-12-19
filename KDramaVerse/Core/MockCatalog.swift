import Foundation

/// Offline demo catalog used in demo mode (UI tests / screenshots).
/// All titles, people and synopses are original placeholders, not real shows.
struct MockDramaService: DramaService {
    var isLive: Bool { false }

    struct Seed: Sendable {
        let id: Int, name: String, original: String, year: Int, episodes: Int, runtime: Int, vote: Double
        let genres: [Int], status: String, overview: String, airing: Bool
    }

    static let seeds: [Seed] = [
        Seed(id: 900001, name: "Spring Letters", original: "봄의 편지", year: 2026, episodes: 16, runtime: 64, vote: 8.7,
             genres: [18, 35], status: "Returning Series",
             overview: "A shy postal worker in Seoul starts answering letters addressed to a bookshop that closed twenty years ago, and one reply finds its way back.", airing: true),
        Seed(id: 900002, name: "The Palace Archivist", original: "궁궐의 기록관", year: 2025, episodes: 20, runtime: 70, vote: 8.9,
             genres: [18, 10768, 9648], status: "Ended",
             overview: "In a fictional Joseon court, a sharp-eyed record keeper discovers that the royal annals are being rewritten overnight.", airing: false),
        Seed(id: 900003, name: "Crimson Umbrella", original: "붉은 우산", year: 2026, episodes: 12, runtime: 58, vote: 8.2,
             genres: [80, 9648, 18], status: "Returning Series",
             overview: "Every rainy night a red umbrella appears at a new crime scene. A rookie detective and a weather forecaster team up to read the pattern.", airing: true),
        Seed(id: 900004, name: "Seven Days of Snow", original: "눈 내리는 칠일", year: 2024, episodes: 16, runtime: 62, vote: 8.4,
             genres: [18, 10765], status: "Ended",
             overview: "Snowed into a mountain inn, seven strangers relive the same week until they tell each other the truth.", airing: false),
        Seed(id: 900005, name: "Jeju Night Market", original: "제주 야시장", year: 2026, episodes: 14, runtime: 60, vote: 7.9,
             genres: [35, 18], status: "Returning Series",
             overview: "A burned-out chef inherits her grandmother's tangerine stall and a rival who sells the exact same thing next door.", airing: true),
        Seed(id: 900006, name: "Code Name: Magpie", original: "코드명 까치", year: 2025, episodes: 12, runtime: 66, vote: 8.1,
             genres: [10759, 80], status: "Ended",
             overview: "A retired intelligence agent goes undercover as a kindergarten bus driver to protect a witness who is six years old.", airing: false),
        Seed(id: 900007, name: "The Matchmaker's Ledger", original: "중매쟁이의 장부", year: 2023, episodes: 16, runtime: 68, vote: 8.0,
             genres: [35, 10768], status: "Ended",
             overview: "A matchmaker with a perfect record keeps a secret ledger of every couple she has ever paired. Then her own name appears in it.", airing: false),
        Seed(id: 900008, name: "Rooftop Melody", original: "옥탑방 멜로디", year: 2026, episodes: 10, runtime: 50, vote: 7.7,
             genres: [18, 35], status: "Returning Series",
             overview: "A failed idol trainee and a noise-complaining neighbor end up writing songs together across a rooftop wall.", airing: true),
        Seed(id: 900009, name: "Ghost of the Old Capital", original: "옛 수도의 유령", year: 2024, episodes: 12, runtime: 60, vote: 8.3,
             genres: [10765, 9648], status: "Ended",
             overview: "A museum night guard can talk to a thousand-year-old ghost who refuses to leave until her stolen crown is returned.", airing: false),
        Seed(id: 900010, name: "Second Bloom", original: "두 번째 꽃", year: 2025, episodes: 16, runtime: 65, vote: 8.6,
             genres: [18, 10766], status: "Ended",
             overview: "Two former classmates, now in their fifties, reopen the flower shop they dreamed of at seventeen.", airing: false),
        Seed(id: 900011, name: "Heir in Overalls", original: "작업복 상속자", year: 2026, episodes: 16, runtime: 64, vote: 7.8,
             genres: [35, 18], status: "Returning Series",
             overview: "The youngest heir of a shipping empire hides on the factory floor to find out who is sinking the company.", airing: true),
        Seed(id: 900012, name: "Hanok Hotel", original: "한옥 호텔", year: 2023, episodes: 12, runtime: 55, vote: 7.6,
             genres: [18, 10751], status: "Ended",
             overview: "Three siblings who haven't spoken in years must run their late father's tiny guesthouse for one final season.", airing: false),
    ]

    static let castNames = ["Han Seo-yeon", "Park Ji-hoon", "Kim Da-in", "Lee Tae-oh", "Choi Ye-rin", "Jung Min-jae",
                            "Yoon Ha-neul", "Kang Do-yun", "Song Ara", "Baek Si-woo", "Moon Chae-won", "Ryu Jun-seo"]
    static let roles = ["Lead", "Lead", "Rival", "Best Friend", "Mother", "Detective", "Grandmother", "Mentor"]

    static func drama(_ s: Seed) -> Drama {
        Drama(id: s.id, name: s.name, originalName: s.original, overview: s.overview, posterPath: nil, backdropPath: nil,
              firstAirDate: "\(s.year)-0\(1 + s.id % 9)-1\(s.id % 9)", voteAverage: s.vote, genreIds: s.genres, originalLanguage: "ko")
    }

    static func episodes(_ s: Seed) -> [Episode] {
        // Airing shows: half the episodes have aired (weekly), the rest are upcoming.
        let today = Calendar(identifier: .gregorian).startOfDay(for: Date())
        let airedCount = s.airing ? s.episodes / 2 : s.episodes
        return (1...s.episodes).map { n in
            let offsetDays = (n - airedCount) * 7 - (s.airing ? 1 : 400)
            let date = today.addingTimeInterval(Double(offsetDays) * 86_400)
            return Episode(id: s.id * 100 + n, name: "Episode \(n)", overview: nil, episodeNumber: n, seasonNumber: 1,
                           airDate: DateParsing.dayString(date), runtime: s.runtime, stillPath: nil)
        }
    }

    static func detail(_ s: Seed) -> DramaDetail {
        let eps = episodes(s)
        let cast = (0..<6).map { i in
            let idx = (s.id + i * 5) % castNames.count
            return CastMember(id: 800_000 + idx, name: castNames[idx], character: roles[i % roles.count], profilePath: nil)
        }
        return DramaDetail(
            id: s.id, name: s.name, originalName: s.original, overview: s.overview, posterPath: nil, backdropPath: nil,
            firstAirDate: drama(s).firstAirDate, lastAirDate: eps.last(where: \.hasAired)?.airDate, status: s.status,
            numberOfEpisodes: s.episodes, numberOfSeasons: 1, episodeRunTime: [s.runtime],
            genres: s.genres.map { Genre(id: $0, name: GenreCatalog.tv[$0] ?? "Drama") },
            networks: [mockNetworks[s.id % 3]],
            seasons: [SeasonSummary(id: s.id * 10, name: "Season 1", seasonNumber: 1, episodeCount: s.episodes, airDate: eps.first?.airDate, posterPath: nil)],
            nextEpisodeToAir: eps.first(where: { !$0.hasAired }), lastEpisodeToAir: eps.last(where: \.hasAired),
            credits: Credits(cast: cast), voteAverage: s.vote)
    }

    static let mockNetworks = [Network(id: 9001, name: "Studio Hana"), Network(id: 9002, name: "Channel Seoul"), Network(id: 9003, name: "Lotus TV")]
    var networks: [Network] { Self.mockNetworks }

    func byNetwork(_ networkId: Int) async throws -> [Drama] {
        Self.seeds.filter { Self.mockNetworks[$0.id % 3].id == networkId }.map(Self.drama)
    }

    func searchPeople(_ query: String) async throws -> [Person] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return [] }
        return Self.castNames.enumerated().filter { $0.element.lowercased().contains(q) }
            .map { Person(id: 800_000 + $0.offset, name: $0.element, profilePath: nil, knownForDepartment: "Acting") }
    }

    func person(id: Int) async throws -> PersonDetail {
        let idx = id - 800_000
        guard Self.castNames.indices.contains(idx) else { throw CatalogError.http(404) }
        let credits = Self.seeds.compactMap { s -> PersonCredit? in
            guard let c = Self.detail(s).credits?.cast.first(where: { $0.id == id }) else { return nil }
            return PersonCredit(id: s.id, name: s.name, character: c.character, posterPath: nil, firstAirDate: Self.drama(s).firstAirDate,
                                originalLanguage: "ko", voteAverage: s.vote)
        }
        return PersonDetail(id: id, name: Self.castNames[idx], biography: "A Seoul-born actor known for warm, grounded performances. (Sample profile.)",
                            profilePath: nil, knownForDepartment: "Acting", placeOfBirth: "Seoul, South Korea", tvCredits: PersonCredits(cast: credits))
    }

    struct MovieSeed: Sendable {
        let imdbNum: Int, name: String, original: String, director: String, year: Int, runtime: Int, vote: Double
        let genres: [Int], overview: String
        var id: Int { KoreanMovieID.id(imdbNumeric: imdbNum) }
    }

    static let movieSeeds: [MovieSeed] = [
        MovieSeed(imdbNum: 900101, name: "Midnight Express to Busan", original: "심야 부산행", director: "Park Min-su",
                  year: 2025, runtime: 124, vote: 8.6, genres: [18, 53],
                  overview: "Strangers sharing a sleeper car uncover a decades-old secret before the last stop on the southern coast."),
        MovieSeed(imdbNum: 900102, name: "The Paper Maker", original: "한지 장인", director: "Seo Ji-hye",
                  year: 2024, runtime: 118, vote: 8.4, genres: [18, 10768],
                  overview: "In a quiet mountain valley, an aging hanji artisan passes down a forbidden ink recipe to his estranged granddaughter."),
        MovieSeed(imdbNum: 900103, name: "Rain on Namsan", original: "남산의 비", director: "Kim Do-hyun",
                  year: 2026, runtime: 112, vote: 8.1, genres: [18, 10749],
                  overview: "Two architects who met during a monsoon power outage reconnect ten years later over the restoration of an old theater."),
        MovieSeed(imdbNum: 900104, name: "Iron Harbor", original: "철의 항구", director: "Choi Tae-joon",
                  year: 2025, runtime: 130, vote: 8.0, genres: [10759, 80, 53],
                  overview: "A dockside customs inspector goes undercover to expose a smuggling ring operating out of Incheon."),
    ]

    static func movieDrama(_ m: MovieSeed) -> Drama {
        Drama(id: m.id, name: m.name, originalName: m.original, overview: m.overview, posterPath: nil, backdropPath: nil,
              firstAirDate: "\(m.year)-05-15", voteAverage: m.vote, genreIds: m.genres, originalLanguage: "ko",
              mediaType: .movie, director: m.director, runtimeMinutes: m.runtime)
    }

    static func movieDetail(_ m: MovieSeed) -> DramaDetail {
        let cast = (0..<4).map { i in
            let idx = (m.imdbNum + i * 3) % castNames.count
            return CastMember(id: 800_000 + idx, name: castNames[idx], character: roles[i % roles.count], profilePath: nil)
        }
        return DramaDetail(
            id: m.id, name: m.name, originalName: m.original, overview: m.overview, posterPath: nil, backdropPath: nil,
            firstAirDate: "\(m.year)-05-15", lastAirDate: nil, status: "Released",
            numberOfEpisodes: 0, numberOfSeasons: 0, episodeRunTime: [m.runtime],
            genres: m.genres.map { Genre(id: $0, name: GenreCatalog.tv[$0] ?? "Drama") },
            networks: nil, seasons: [], nextEpisodeToAir: nil, lastEpisodeToAir: nil,
            credits: Credits(cast: cast), voteAverage: m.vote, mediaType: .movie, director: m.director
        )
    }

    func section(_ section: CatalogSection) async throws -> [Drama] {
        let all = Self.seeds
        switch section {
        case .trending: return [1, 3, 2, 5, 10, 4, 8, 11].map { Self.drama(all[$0 - 1]) }
        case .airing: return all.filter(\.airing).map(Self.drama)
        case .topRated: return all.sorted { $0.vote > $1.vote }.map(Self.drama)
        case .movies: return Self.movieSeeds.map(Self.movieDrama)
        }
    }

    func byGenre(_ genreId: Int) async throws -> [Drama] {
        let dramas = Self.seeds.filter { $0.genres.contains(genreId) }.map(Self.drama)
        let movies = Self.movieSeeds.filter { $0.genres.contains(genreId) }.map(Self.movieDrama)
        return dramas + movies
    }

    func search(_ query: String) async throws -> [Drama] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return [] }
        let dramas = Self.seeds.filter { $0.name.lowercased().contains(q) || $0.original.contains(q) || $0.overview.lowercased().contains(q) }
            .map(Self.drama)
        let movies = Self.movieSeeds.filter { $0.name.lowercased().contains(q) || $0.original.contains(q) || $0.director.lowercased().contains(q) || $0.overview.lowercased().contains(q) }
            .map(Self.movieDrama)
        return dramas + movies
    }

    func detail(id: Int) async throws -> DramaDetail {
        if let m = Self.movieSeeds.first(where: { $0.id == id }) { return Self.movieDetail(m) }
        guard let s = Self.seeds.first(where: { $0.id == id }) else { throw CatalogError.http(404) }
        return Self.detail(s)
    }

    func season(showId: Int, number: Int) async throws -> SeasonDetail {
        if KoreanMovieID.isMovie(showId) {
            return SeasonDetail(id: showId, name: "Film", seasonNumber: 0, episodes: [])
        }
        guard let s = Self.seeds.first(where: { $0.id == showId }) else { throw CatalogError.http(404) }
        return SeasonDetail(id: s.id * 10, name: "Season 1", seasonNumber: 1, episodes: Self.episodes(s))
    }
}
