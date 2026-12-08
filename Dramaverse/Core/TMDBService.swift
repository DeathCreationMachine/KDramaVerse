import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

enum CatalogSection: String, Sendable, CaseIterable {
    case trending, airing, topRated
    var title: String {
        switch self {
        case .trending: "Trending K-Dramas"
        case .airing: "Airing This Week"
        case .topRated: "All-Time Favorites"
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

enum TMDBImage {
    static func url(_ path: String?, size: String = "w500") -> URL? {
        guard let path, path.hasPrefix("/") else { return nil }
        return URL(string: "https://image.tmdb.org/t/p/\(size)\(path)")
    }
}

enum TMDBGenres {
    static let tv: [Int: String] = [
        10759: "Action & Adventure", 16: "Animation", 35: "Comedy", 80: "Crime", 99: "Documentary",
        18: "Drama", 10751: "Family", 10762: "Kids", 9648: "Mystery", 10763: "News", 10764: "Reality",
        10765: "Sci-Fi & Fantasy", 10766: "Soap", 10767: "Talk", 10768: "War & Politics", 37: "Western",
    ]
    static let browsable: [Genre] = [
        Genre(id: 18, name: "Drama"), Genre(id: 35, name: "Comedy"), Genre(id: 10765, name: "Fantasy"),
        Genre(id: 80, name: "Crime"), Genre(id: 9648, name: "Mystery"), Genre(id: 10759, name: "Action"),
        Genre(id: 10766, name: "Soap"), Genre(id: 10768, name: "Historical"),
    ]
}

enum TMDBNetworks {
    /// TMDB network IDs for major Korean broadcasters and streamers.
    static let korean: [Network] = [
        Network(id: 866, name: "tvN"), Network(id: 885, name: "JTBC"), Network(id: 342, name: "KBS2"),
        Network(id: 97, name: "MBC"), Network(id: 156, name: "SBS"), Network(id: 213, name: "Netflix"), Network(id: 2739, name: "Disney+"),
    ]
}

enum TMDBError: Error, LocalizedError {
    case http(Int)
    var errorDescription: String? {
        switch self {
        case .http(let code): "TMDB returned HTTP \(code)."
        }
    }
}

/// Live TMDB v3 client. Accepts either a v3 API key or a v4 read-access token.
struct TMDBClient: DramaService {
    let apiKey: String
    var session: URLSession = .shared
    var isLive: Bool { true }

    private static let base = URL(string: "https://api.themoviedb.org/3")!

    static func makeDecoder() -> JSONDecoder {
        let d = JSONDecoder()
        d.keyDecodingStrategy = .convertFromSnakeCase
        return d
    }

    private func get<T: Decodable & Sendable>(_ path: String, _ query: [String: String] = [:]) async throws -> T {
        var comps = URLComponents(url: Self.base.appendingPathComponent(path), resolvingAgainstBaseURL: false)!
        var items = query.map { URLQueryItem(name: $0.key, value: $0.value) }
        items.append(URLQueryItem(name: "language", value: "en-US"))
        let isBearer = apiKey.count > 60 && apiKey.contains(".")
        if !isBearer { items.append(URLQueryItem(name: "api_key", value: apiKey)) }
        comps.queryItems = items.sorted { $0.name < $1.name }
        var req = URLRequest(url: comps.url!)
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        if isBearer { req.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization") }
        let (data, response) = try await session.data(for: req)
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) { throw TMDBError.http(http.statusCode) }
        return try Self.makeDecoder().decode(T.self, from: data)
    }

    private var koreanTV: [String: String] { ["with_original_language": "ko", "include_adult": "false"] }

    func section(_ section: CatalogSection) async throws -> [Drama] {
        var q = koreanTV
        switch section {
        case .trending:
            q["sort_by"] = "popularity.desc"
        case .airing:
            let now = Date()
            q["sort_by"] = "popularity.desc"
            q["air_date.gte"] = DateParsing.dayString(now.addingTimeInterval(-3 * 86_400))
            q["air_date.lte"] = DateParsing.dayString(now.addingTimeInterval(7 * 86_400))
        case .topRated:
            q["sort_by"] = "vote_average.desc"
            q["vote_count.gte"] = "300"
        }
        let page: PagedResults<Drama> = try await get("discover/tv", q)
        return page.results
    }

    func byGenre(_ genreId: Int) async throws -> [Drama] {
        var q = koreanTV
        q["sort_by"] = "popularity.desc"
        q["with_genres"] = String(genreId)
        let page: PagedResults<Drama> = try await get("discover/tv", q)
        return page.results
    }

    var networks: [Network] { TMDBNetworks.korean }

    func byNetwork(_ networkId: Int) async throws -> [Drama] {
        var q = koreanTV
        q["sort_by"] = "popularity.desc"
        q["with_networks"] = String(networkId)
        let page: PagedResults<Drama> = try await get("discover/tv", q)
        return page.results
    }

    func searchPeople(_ query: String) async throws -> [Person] {
        let trimmed = query.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return [] }
        let page: PagedResults<Person> = try await get("search/person", ["query": trimmed, "include_adult": "false"])
        return page.results
    }

    func person(id: Int) async throws -> PersonDetail {
        try await get("person/\(id)", ["append_to_response": "tv_credits"])
    }

    func search(_ query: String) async throws -> [Drama] {
        let trimmed = query.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return [] }
        let page: PagedResults<Drama> = try await get("search/tv", ["query": trimmed, "include_adult": "false"])
        // Search can't filter by language server-side, so keep Korean-language titles only.
        return page.results.filter { $0.originalLanguage == "ko" }
    }

    func detail(id: Int) async throws -> DramaDetail {
        try await get("tv/\(id)", ["append_to_response": "credits"])
    }

    func season(showId: Int, number: Int) async throws -> SeasonDetail {
        try await get("tv/\(showId)/season/\(number)")
    }
}
