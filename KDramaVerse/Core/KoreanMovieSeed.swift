import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Curated catalog of iconic & recent Korean films plus free, no-key live movie search.
enum KoreanMovieSeed {
    struct Entry: Sendable {
        let imdbNumericId: Int
        let name: String
        let originalName: String
        let director: String
        let year: Int
        let runtimeMinutes: Int
        let voteAverage: Double
        let genreIds: [Int]
        let overview: String
        let posterPath: String
        let cast: [String]

        var id: Int { KoreanMovieID.id(imdbNumeric: imdbNumericId) }

        var drama: Drama {
            Drama(
                id: id,
                name: name,
                originalName: originalName,
                overview: overview,
                posterPath: posterPath,
                backdropPath: nil,
                firstAirDate: "\(year)-01-01",
                voteAverage: voteAverage,
                genreIds: genreIds,
                originalLanguage: "ko",
                mediaType: .movie,
                director: director,
                runtimeMinutes: runtimeMinutes
            )
        }

        var detail: DramaDetail {
            let castMembers = cast.enumerated().map { idx, actor in
                CastMember(id: 950_000 + (imdbNumericId % 10_000) * 10 + idx, name: actor, character: nil, profilePath: nil)
            }
            return DramaDetail(
                id: id,
                name: name,
                originalName: originalName,
                overview: overview,
                posterPath: posterPath,
                backdropPath: nil,
                firstAirDate: "\(year)-01-01",
                lastAirDate: nil,
                status: "Released",
                numberOfEpisodes: 0,
                numberOfSeasons: 0,
                episodeRunTime: [runtimeMinutes],
                genres: genreIds.map { Genre(id: $0, name: GenreCatalog.tv[$0] ?? "Drama") },
                networks: nil,
                seasons: [],
                nextEpisodeToAir: nil,
                lastEpisodeToAir: nil,
                credits: Credits(cast: castMembers),
                voteAverage: voteAverage,
                mediaType: .movie,
                director: director
            )
        }
    }

    static let all: [Entry] = [
        Entry(imdbNumericId: 6751668, name: "Parasite", originalName: "기생충", director: "Bong Joon Ho", year: 2019, runtimeMinutes: 132, voteAverage: 8.5, genreIds: [18, 53, 35], overview: "Greed and class discrimination threaten the newly formed symbiotic relationship between the wealthy Park family and the destitute Kim clan.", posterPath: "https://m.media-amazon.com/images/M/MV5BYjk1Y2U4MjQtY2ZiNS00OWQyLWI3MmYtZWUwNmRjYWRiNWNhXkEyXkFqcGc@._V1_UX600_.jpg", cast: ["Song Kang-ho", "Lee Sun-kyun"]),
        Entry(imdbNumericId: 5700672, name: "Train to Busan", originalName: "부산행", director: "Yeon Sang-ho", year: 2016, runtimeMinutes: 118, voteAverage: 7.6, genreIds: [10759, 27, 53], overview: "While a zombie virus breaks out in South Korea, passengers struggle to survive on the high-speed train from Seoul to Busan.", posterPath: "https://m.media-amazon.com/images/M/MV5BODA3OTM4NWQtMjU1OS00NzA2LTlhZDAtYjU2YjM5MWUxNTdiXkEyXkFqcGc@._V1_UX600_.jpg", cast: ["Gong Yoo", "Jung Yu-mi"]),
        Entry(imdbNumericId: 364569, name: "Oldboy", originalName: "올드보이", director: "Park Chan-wook", year: 2003, runtimeMinutes: 120, voteAverage: 8.3, genreIds: [10759, 18, 9648], overview: "After being kidnapped and imprisoned for fifteen years without explanation, Oh Dae-su is suddenly released and given five days to uncover his captor's motive.", posterPath: "https://m.media-amazon.com/images/M/MV5BMTAwNzNjYWItZmI0Ni00ZTcyLWIwNWMtZjlmNGMxZTEyYTJmXkEyXkFqcGc@._V1_UX600_.jpg", cast: ["Choi Min-sik", "Yoo Ji-tae"]),
        Entry(imdbNumericId: 353969, name: "Memories of Murder", originalName: "살인의 추억", director: "Bong Joon Ho", year: 2003, runtimeMinutes: 131, voteAverage: 8.1, genreIds: [80, 18, 9648], overview: "In a small Korean province in 1986, two detectives struggle with the case of multiple young women found murdered by an unknown culprit.", posterPath: "https://m.media-amazon.com/images/M/MV5BYmRjOWE5NmMtYTdkYS00ODFlLWJiMTMtYzE2NDZlZjlkZDQ0XkEyXkFqcGc@._V1_UX600_.jpg", cast: ["Song Kang-ho", "Kim Sang-kyung"]),
        Entry(imdbNumericId: 4016934, name: "The Handmaiden", originalName: "아가씨", director: "Park Chan-wook", year: 2016, runtimeMinutes: 145, voteAverage: 8.1, genreIds: [18, 10749, 53], overview: "A young woman is hired as a handmaiden to a Japanese heiress in 1930s Korea, but she is secretly involved in a plot to defraud her.", posterPath: "https://m.media-amazon.com/images/M/MV5BOTllZDI1OGItOGUxNS00OGZhLWIzMjAtYzllZTY1YTA0ZmYwXkEyXkFqcGc@._V1_UX600_.jpg", cast: ["Kim Min-hee", "Ha Jung-woo"]),
        Entry(imdbNumericId: 12477480, name: "Decision to Leave", originalName: "헤어질 결심", director: "Park Chan-wook", year: 2022, runtimeMinutes: 138, voteAverage: 7.3, genreIds: [80, 18, 9648, 10749], overview: "A detective investigating a man's death in the mountains meets the dead man's mysterious wife and develops an obsession that clouds his judgment.", posterPath: "https://m.media-amazon.com/images/M/MV5BN2NhZjcxYjItNDhlOC00Y2U2LWE4NDktMDJhNTQ1NzNjMmNmXkEyXkFqcGc@._V1_UX600_.jpg", cast: ["Wei Tang", "Park Hae-il"]),
        Entry(imdbNumericId: 27802490, name: "Exhuma", originalName: "파묘", director: "Jang Jae-hyun", year: 2024, runtimeMinutes: 134, voteAverage: 7.0, genreIds: [27, 9648, 53], overview: "Two shamans, a feng shui master, and a mortician join forces to exhume a cursed ancestral grave after a wealthy family suffers a series of supernatural events.", posterPath: "https://m.media-amazon.com/images/M/MV5BOTA1OTY1NTYtNDEzZS00OTgyLWI1NWEtNDI5NjBhOTIwNzIyXkEyXkFqcGc@._V1_UX600_.jpg", cast: ["Choi Min-sik", "Kim Go-eun"]),
        Entry(imdbNumericId: 13238346, name: "Past Lives", originalName: "패스트 라이브즈", director: "Celine Song", year: 2023, runtimeMinutes: 106, voteAverage: 7.8, genreIds: [18, 10749], overview: "Nora and Hae Sung, two deeply connected childhood friends, are wrested apart after Nora's family emigrates from South Korea and reunite decades later in New York.", posterPath: "https://m.media-amazon.com/images/M/MV5BYjQyMTNhNjUtN2VmYy00NWRhLTkwOTctMGVmNTBmNDIxYjZhXkEyXkFqcGc@._V1_UX600_.jpg", cast: ["Greta Lee", "Teo Yoo"]),
        Entry(imdbNumericId: 10633456, name: "Minari", originalName: "미나리", director: "Lee Isaac Chung", year: 2020, runtimeMinutes: 115, voteAverage: 7.4, genreIds: [18], overview: "A Korean-American family moves to an Arkansas farm in search of their own American Dream, finding resilience in what truly makes a home.", posterPath: "https://m.media-amazon.com/images/M/MV5BNWVmNDE3YzMtZWQ3Ny00YjhkLWEzN2QtZjNhYWNlMGI2N2NkXkEyXkFqcGc@._V1_UX600_.jpg", cast: ["Steven Yeun", "Han Ye-ri"]),
        Entry(imdbNumericId: 5215952, name: "The Wailing", originalName: "곡성", director: "Na Hong-jin", year: 2016, runtimeMinutes: 156, voteAverage: 7.4, genreIds: [27, 9648, 53], overview: "Soon after a stranger arrives in a quiet mountain village, a mysterious sickness starts spreading and a local policeman is drawn into the investigation to save his daughter.", posterPath: "https://m.media-amazon.com/images/M/MV5BODkwMTgxNjA2NF5BMl5BanBnXkFtZTgwMDc0OTcwOTE@._V1_UX600_.jpg", cast: ["Jun Kunimura", "Hwang Jung-min"]),
        Entry(imdbNumericId: 6878038, name: "A Taxi Driver", originalName: "택시운전사", director: "Jang Hoon", year: 2017, runtimeMinutes: 137, voteAverage: 7.9, genreIds: [18, 10768], overview: "A widowed Seoul taxi driver drives a German reporter to Gwangju in May 1980, witnessing the uprising and risking everything to help tell the story to the world.", posterPath: "https://m.media-amazon.com/images/M/MV5BNTczN2QxM2MtMjBkYi00ZDk4LWI3MGYtMzcyYTAxM2JmMzJiXkEyXkFqcGc@._V1_UX600_.jpg", cast: ["Song Kang-ho", "Thomas Kretschmann"]),
        Entry(imdbNumericId: 13056052, name: "Broker", originalName: "브로커", director: "Hirokazu Kore-eda", year: 2022, runtimeMinutes: 129, voteAverage: 7.1, genreIds: [18], overview: "Two brokers who find new parents for abandoned babies set out on an unexpected road trip with a young mother and the detectives trailing them.", posterPath: "https://m.media-amazon.com/images/M/MV5BZDRmYTY2ZTgtZDJlNi00OTBhLTg4MjYtNTQ0YmZjOWNlYWQzXkEyXkFqcGc@._V1_UX600_.jpg", cast: ["Song Kang-ho", "Gang Dong-won"]),
        Entry(imdbNumericId: 7282468, name: "Burning", originalName: "버닝", director: "Lee Chang-dong", year: 2018, runtimeMinutes: 148, voteAverage: 7.5, genreIds: [18, 9648, 53], overview: "An aspiring writer agrees to look after his childhood friend's cat while she travels, only to become unsettled by the enigmatic wealthy man she brings back.", posterPath: "https://m.media-amazon.com/images/M/MV5BZWU3YzgzMTgtOTIwYi00MmNkLWExYWEtZTEyOTAzYzEwM2Q2XkEyXkFqcGc@._V1_UX600_.jpg", cast: ["Yoo Ah-in", "Steven Yeun"]),
        Entry(imdbNumericId: 1588170, name: "I Saw the Devil", originalName: "악마를 보았다", director: "Kim Jee-woon", year: 2010, runtimeMinutes: 144, voteAverage: 7.8, genreIds: [10759, 80, 53], overview: "A secret agent exacts relentless revenge on a serial killer through a series of captures and releases after the killer murders his fiancée.", posterPath: "https://m.media-amazon.com/images/M/MV5BM2Q1ZGZiNTYtMWNjOC00NmU2LTg1MDQtZGZkNmY0Y2RlOTBmXkEyXkFqcGc@._V1_UX600_.jpg", cast: ["Lee Byung-hun", "Choi Min-sik"]),
        Entry(imdbNumericId: 1190539, name: "The Chaser", originalName: "추격자", director: "Na Hong-jin", year: 2008, runtimeMinutes: 125, voteAverage: 7.8, genreIds: [10759, 80, 53], overview: "A disgraced ex-detective races through the streets of Seoul to track down a missing woman before a cold-blooded killer strikes again.", posterPath: "https://m.media-amazon.com/images/M/MV5BZGZjMDU2ODAtMzFlNy00MWU1LWE1YTEtYTFmZTE0ZmEyYjYxXkEyXkFqcGc@._V1_UX600_.jpg", cast: ["Kim Yoon-seok", "Ha Jung-woo"]),
        Entry(imdbNumericId: 1216496, name: "Mother", originalName: "마더", director: "Bong Joon Ho", year: 2009, runtimeMinutes: 129, voteAverage: 7.8, genreIds: [80, 18, 9648], overview: "A devoted mother fiercely sets out to prove her son's innocence after he is wrongly accused of a horrific murder in their quiet town.", posterPath: "https://m.media-amazon.com/images/M/MV5BMTQzMTg0NDA1M15BMl5BanBnXkFtZTgwODUzMTE0MjE@._V1_UX600_.jpg", cast: ["Kim Hye-ja", "Won Bin"]),
        Entry(imdbNumericId: 468492, name: "The Host", originalName: "괴물", director: "Bong Joon Ho", year: 2006, runtimeMinutes: 120, voteAverage: 7.1, genreIds: [10759, 18, 27], overview: "When a giant mutated creature emerges from Seoul's Han River and abducts a young girl, her dysfunctional family bands together to rescue her.", posterPath: "https://m.media-amazon.com/images/M/MV5BMjZkZThmZjMtZWQzMS00NGY0LThlNjUtNzEyNDRiOGRlZmQwXkEyXkFqcGc@._V1_UX600_.jpg", cast: ["Song Kang-ho", "Byun Hee-Bong"]),
        Entry(imdbNumericId: 1706620, name: "Snowpiercer", originalName: "설국열차", director: "Bong Joon Ho", year: 2013, runtimeMinutes: 126, voteAverage: 7.1, genreIds: [10759, 18, 10765], overview: "In a frozen future where humanity's last survivors live aboard a perpetually moving train, a class revolution erupts from the tail car.", posterPath: "https://m.media-amazon.com/images/M/MV5BMTQ3NzA1MTY3MV5BMl5BanBnXkFtZTgwNzE2Mzg5MTE@._V1_UX600_.jpg", cast: ["Chris Evans", "Jamie Bell"]),
        Entry(imdbNumericId: 2659414, name: "Miracle in Cell No. 7", originalName: "7번방의 선물", director: "Lee Hwan-kyung", year: 2013, runtimeMinutes: 127, voteAverage: 8.1, genreIds: [35, 18], overview: "A wrongfully imprisoned father with an intellectual disability wins the hearts of his cellmates, who plot to smuggle his young daughter into Cell No. 7.", posterPath: "https://m.media-amazon.com/images/M/MV5BNDg0NmExZjYtNjBkYS00ZmRiLTk4MjQtYjM4YTFiMTBlZjlkXkEyXkFqcGc@._V1_UX600_.jpg", cast: ["Ryu Seung-ryong", "Kal So-won"]),
        Entry(imdbNumericId: 9541602, name: "Extreme Job", originalName: "극한직업", director: "Lee Byeong-heon", year: 2019, runtimeMinutes: 111, voteAverage: 7.1, genreIds: [10759, 35, 80], overview: "A struggling narcotics squad opens a fried chicken restaurant as a stakeout cover, only for their recipe to become a runaway culinary sensation.", posterPath: "https://m.media-amazon.com/images/M/MV5BNjkwYmRiY2EtYTAwZi00ZTA1LTk4OTgtNzlhYTVlM2RmOWExXkEyXkFqcGc@._V1_UX600_.jpg", cast: ["Ryu Seung-ryong", "Lee Hanee"]),
        Entry(imdbNumericId: 7468056, name: "The Outlaws", originalName: "범죄도시", director: "Kang Yoon-sung", year: 2017, runtimeMinutes: 121, voteAverage: 7.2, genreIds: [10759, 80, 53], overview: "A no-nonsense detective in Seoul's Chinatown works to keep the peace while taking down a ruthless rival gang leader.", posterPath: "https://m.media-amazon.com/images/M/MV5BZTBlOGY0MDMtZmNmMy00ZjJjLWFhNjctNDg4NmI1M2E1NDRhXkEyXkFqcGc@._V1_UX600_.jpg", cast: ["Ma Dong-seok", "Yoon Kyesang"]),
        Entry(imdbNumericId: 15838850, name: "The Roundup", originalName: "범죄도시 2", director: "Lee Sang-yong", year: 2022, runtimeMinutes: 106, voteAverage: 7.0, genreIds: [10759, 80, 53], overview: "Detective Ma Seok-do heads abroad to extradite a suspect and uncovers a brutal string of crimes targeting Korean tourists.", posterPath: "https://m.media-amazon.com/images/M/MV5BYTlkZDk1NzUtMWFmZC00NjMzLWExNzEtZTA5N2M2ZDg5MzI2XkEyXkFqcGc@._V1_UX600_.jpg", cast: ["Ma Dong-seok", "Son Sukku"]),
        Entry(imdbNumericId: 7160070, name: "Along with the Gods: The Two Worlds", originalName: "신과함께-죄와 벌", director: "Kim Yong-hwa", year: 2017, runtimeMinutes: 139, voteAverage: 7.2, genreIds: [10759, 18, 10765], overview: "Following an unexpected death, a heroic firefighter is escorted by three afterlife guardians through seven trials in forty-nine days.", posterPath: "https://m.media-amazon.com/images/M/MV5BOTM0NWVlNzctNjdjMC00OTZmLTlkMjMtYWI2MGM5N2RkZjk1XkEyXkFqcGc@._V1_UX600_.jpg", cast: ["Ha Jung-woo", "Cha Tae-hyun"]),
        Entry(imdbNumericId: 7057496, name: "Forgotten", originalName: "기억의 밤", director: "Jang Hang-jun", year: 2017, runtimeMinutes: 108, voteAverage: 7.4, genreIds: [9648, 53], overview: "When his abducted older brother returns nineteen days later with no memory of what happened, a young man sets out to uncover the unsettling truth.", posterPath: "https://m.media-amazon.com/images/M/MV5BYWU5YzhiNTEtMDg5ZC00ZWRiLTkyNmItYzRkNGNmMzY5NmRmXkEyXkFqcGc@._V1_UX600_.jpg", cast: ["Kang Ha-neul", "Kim Mu-yeol"]),
        Entry(imdbNumericId: 10530176, name: "The Call", originalName: "콜", director: "Lee Chung-hyun", year: 2020, runtimeMinutes: 112, voteAverage: 7.1, genreIds: [80, 27, 9648, 53], overview: "Connected by a cordless phone in the same house twenty years apart, a serial killer puts another woman's past—and life—on the line to change her own fate.", posterPath: "https://m.media-amazon.com/images/M/MV5BYzZlOGEyZTMtYmIxYS00NmIxLWIwNjYtMzY3Yjg2OThjODU2XkEyXkFqcGc@._V1_UX600_.jpg", cast: ["Park Shin-hye", "Jeon Jong-seo"]),
        Entry(imdbNumericId: 16900880, name: "Kill Boksoon", originalName: "길복순", director: "Byun Sung-hyun", year: 2023, runtimeMinutes: 137, voteAverage: 6.6, genreIds: [10759, 80, 53], overview: "At work, she's a renowned assassin; at home, she's a single mom to a teenage daughter. Killing is easy—parenting is the hard part.", posterPath: "https://m.media-amazon.com/images/M/MV5BZjkyOTBlMmItYTFmNS00ZDZkLTk5OTktODEwZWJhOGQ3OTI0XkEyXkFqcGc@._V1_UX600_.jpg", cast: ["Jeon Do-yeon", "Sul Kyung-gu"]),
        Entry(imdbNumericId: 13086266, name: "Concrete Utopia", originalName: "콘크리트 유토피아", director: "Um Tae-hwa", year: 2023, runtimeMinutes: 130, voteAverage: 6.7, genreIds: [10759, 18, 53], overview: "After a massive earthquake reduces Seoul to rubble, the residents of the only standing apartment building form a tense new order to survive.", posterPath: "https://m.media-amazon.com/images/M/MV5BZjEwOTcwMTgtODVjYi00NWI1LWFmNGItMTEzZWE5YTAzOGJkXkEyXkFqcGc@._V1_UX600_.jpg", cast: ["Lee Byung-hun", "Park Seo-joon"]),
        Entry(imdbNumericId: 22507524, name: "12.12: The Day", originalName: "서울의 봄", director: "Kim Sung-su", year: 2023, runtimeMinutes: 141, voteAverage: 7.6, genreIds: [18, 10768], overview: "Over nine tense hours in Seoul, a loyal capital garrison commander stands against a military coup to defend the city.", posterPath: "https://m.media-amazon.com/images/M/MV5BYjUxMjY2ZjgtMzJkMC00YTQzLTlkYjctYWFhYjE0ZGIxOTEzXkEyXkFqcGc@._V1_UX600_.jpg", cast: ["Hwang Jung-min", "Jung Woo-sung"]),
        Entry(imdbNumericId: 4768764, name: "Veteran", originalName: "베테랑", director: "Ryoo Seung-wan", year: 2015, runtimeMinutes: 123, voteAverage: 7.0, genreIds: [10759, 35, 80], overview: "A tenacious veteran detective refuses to back down as he pursues an untouchable young chaebol heir responsible for a brutal cover-up.", posterPath: "https://m.media-amazon.com/images/M/MV5BYzI1Y2FkMDItMmMxNi00ZmJhLWEzMGUtOTdiOTc4YmZiOGE4XkEyXkFqcGc@._V1_UX600_.jpg", cast: ["Hwang Jung-min", "Yoo Ah-in"]),
        Entry(imdbNumericId: 3967856, name: "Okja", originalName: "옥자", director: "Bong Joon Ho", year: 2017, runtimeMinutes: 120, voteAverage: 7.3, genreIds: [10759, 18, 10765], overview: "A young girl living in the mountains of South Korea risks everything to stop a powerful multinational company from abducting her best friend—a gentle super-pig.", posterPath: "https://m.media-amazon.com/images/M/MV5BMjQxMTcxNDgxN15BMl5BanBnXkFtZTgwOTczNTIzMjI@._V1_UX600_.jpg", cast: ["Tilda Swinton", "Paul Dano"]),
    ]

    static let byId: [Int: Entry] = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })
}

// MARK: - Live Korean Movie Search & Lookup (free, no-key IMDb Suggestion API)

actor KoreanMovieService {
    static let shared = KoreanMovieService()

    private let session: URLSession
    private var cache: [Int: Drama] = [:]
    private var castCache: [Int: [String]] = [:]

    init(session: URLSession = .shared) {
        self.session = session
    }

    struct SuggestionResponse: Decodable, Sendable {
        struct Image: Decodable, Sendable { var imageUrl: String? }
        struct Item: Decodable, Sendable {
            var id: String
            var l: String?
            var qid: String?
            var s: String?
            var y: Int?
            var i: Image?
        }
        var d: [Item]?
    }

    nonisolated static func upgradedPosterURL(_ raw: String?) -> String? {
        guard let raw, !raw.isEmpty else { return nil }
        let https = raw.replacingOccurrences(of: "http://", with: "https://")
        if https.contains("._V1_.jpg") {
            return https.replacingOccurrences(of: "._V1_.jpg", with: "._V1_UX600_.jpg")
        }
        return https
    }

    nonisolated static func parseSuggestionJSON(_ data: Data) -> [(drama: Drama, cast: [String])] {
        guard let decoded = try? JSONDecoder().decode(SuggestionResponse.self, from: data) else { return [] }
        var out: [(Drama, [String])] = []
        for item in decoded.d ?? [] {
            guard item.qid == "movie", item.id.hasPrefix("tt"),
                  let num = Int(item.id.dropFirst(2)),
                  let title = item.l, !title.isEmpty else { continue }
            let movieId = KoreanMovieID.id(imdbNumeric: num)
            if let seeded = KoreanMovieSeed.byId[movieId] {
                out.append((seeded.drama, seeded.cast))
                continue
            }
            let cast = (item.s ?? "").split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            let overview = cast.isEmpty ? "Feature film." : "Starring \(cast.joined(separator: ", "))."
            let drama = Drama(
                id: movieId,
                name: title,
                originalName: nil,
                overview: overview,
                posterPath: upgradedPosterURL(item.i?.imageUrl),
                backdropPath: nil,
                firstAirDate: item.y.map { "\($0)-01-01" },
                voteAverage: nil,
                genreIds: [18],
                originalLanguage: "ko",
                mediaType: .movie,
                director: nil,
                runtimeMinutes: 120
            )
            out.append((drama, cast))
        }
        return out
    }

    func search(_ query: String) async -> [Drama] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        let q = trimmed.lowercased()

        // 1. Instant local matches from curated Korean movies
        var seen = Set<Int>()
        var results: [Drama] = []
        for entry in KoreanMovieSeed.all {
            let matches = entry.name.lowercased().contains(q)
                || entry.originalName.lowercased().contains(q)
                || entry.director.lowercased().contains(q)
                || entry.cast.contains { $0.lowercased().contains(q) }
            if matches, seen.insert(entry.id).inserted {
                results.append(entry.drama)
            }
        }

        // 2. Live search via free, no-key IMDb Suggestion API
        if let encoded = trimmed.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed),
           let url = URL(string: "https://v3.sg.media-imdb.com/suggestion/x/\(encoded).json") {
            var req = URLRequest(url: url)
            req.timeoutInterval = 10
            if let (data, resp) = try? await session.data(for: req),
               (resp as? HTTPURLResponse)?.statusCode == 200 {
                for (drama, cast) in Self.parseSuggestionJSON(data) {
                    cache[drama.id] = drama
                    if !cast.isEmpty { castCache[drama.id] = cast }
                    if seen.insert(drama.id).inserted {
                        results.append(drama)
                    }
                }
            }
        }
        return results
    }

    func detail(id: Int) async throws -> DramaDetail {
        if let seeded = KoreanMovieSeed.byId[id] { return seeded.detail }
        if let cached = cache[id] { return makeDetail(from: cached, cast: castCache[id] ?? []) }
        if let tt = KoreanMovieID.imdbTag(from: id),
           let url = URL(string: "https://v3.sg.media-imdb.com/suggestion/t/\(tt).json") {
            var req = URLRequest(url: url)
            req.timeoutInterval = 10
            if let (data, resp) = try? await session.data(for: req),
               (resp as? HTTPURLResponse)?.statusCode == 200,
               let hit = Self.parseSuggestionJSON(data).first(where: { $0.drama.id == id }) {
                cache[id] = hit.drama
                if !hit.cast.isEmpty { castCache[id] = hit.cast }
                return makeDetail(from: hit.drama, cast: hit.cast)
            }
        }
        throw CatalogError.http(404)
    }

    private func makeDetail(from d: Drama, cast: [String]) -> DramaDetail {
        let members = cast.enumerated().map { idx, actor in
            CastMember(id: 960_000 + (d.id % 10_000) * 10 + idx, name: actor, character: nil, profilePath: nil)
        }
        let runtime = d.runtimeMinutes ?? 120
        return DramaDetail(
            id: d.id,
            name: d.name,
            originalName: d.originalName,
            overview: d.overview,
            posterPath: d.posterPath,
            backdropPath: d.backdropPath,
            firstAirDate: d.firstAirDate,
            lastAirDate: nil,
            status: "Released",
            numberOfEpisodes: 0,
            numberOfSeasons: 0,
            episodeRunTime: [runtime],
            genres: (d.genreIds ?? [18]).map { Genre(id: $0, name: GenreCatalog.tv[$0] ?? "Drama") },
            networks: nil,
            seasons: [],
            nextEpisodeToAir: nil,
            lastEpisodeToAir: nil,
            credits: Credits(cast: members),
            voteAverage: d.voteAverage,
            mediaType: .movie,
            director: d.director
        )
    }
}
