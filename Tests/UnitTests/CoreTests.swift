import Foundation
import XCTest
#if canImport(DramaverseCore)
@testable import DramaverseCore
#else
@testable import Dramaverse
#endif

final class CoreTests: XCTestCase {
    func testProfanityFilter() {
        let f = ProfanityFilter.shared
        XCTAssertTrue(f.containsProfanity("this is SHIT"))
        XCTAssertTrue(f.containsProfanity("f.u.c.k this"))
        XCTAssertTrue(f.containsProfanity("sh1t"))
        XCTAssertTrue(f.containsProfanity("f u c k"))
        XCTAssertTrue(f.containsProfanity("완전 씨발"))
        XCTAssertFalse(f.containsProfanity("The therapist in Spring Letters is great"))
        XCTAssertFalse(f.containsProfanity("Scunthorpe classic assessment"))
        XCTAssertFalse(f.containsProfanity("Who referred you to this drama?"))
    }

    func testConfigTreatsPlaceholdersAsMissing() {
        XCTAssertNil(AppConfig.clean(""))
        XCTAssertNil(AppConfig.clean("$(TMDB_API_KEY)"))
        XCTAssertNil(AppConfig.clean("YOUR_KEY_HERE"))
        XCTAssertEqual(AppConfig.clean(" abc "), "abc")
        XCTAssertEqual(AppConfig.supabaseURL(from: "xyz.supabase.co")?.absoluteString, "https://xyz.supabase.co")
        let empty = AppConfig(tmdbAPIKey: nil, supabaseURL: nil, supabaseAnonKey: nil, unityGameID: nil)
        XCTAssertFalse(empty.hasTMDB || empty.hasSupabase || empty.hasAds)
    }

    func testTMDBDecoding() throws {
        let json = """
        {"id":1,"name":"X","original_name":"엑스","overview":"o","poster_path":"/p.jpg","first_air_date":"2024-03-01",
         "number_of_episodes":16,"episode_run_time":[0,62],"genres":[{"id":18,"name":"Drama"}],
         "seasons":[{"id":5,"name":"Specials","season_number":0},{"id":6,"name":"Season 1","season_number":1,"episode_count":16}],
         "credits":{"cast":[{"id":9,"name":"A","character":"B","profile_path":null}]}}
        """
        let d = try TMDBClient.makeDecoder().decode(DramaDetail.self, from: Data(json.utf8))
        XCTAssertEqual(d.originalName, "엑스")
        XCTAssertEqual(d.runtimeMinutes, 62)
        XCTAssertEqual(d.realSeasons.count, 1)
        XCTAssertEqual(d.credits?.cast.first?.character, "B")
        XCTAssertEqual(d.year, "2024")
        XCTAssertEqual(TMDBImage.url("/p.jpg")?.absoluteString, "https://image.tmdb.org/t/p/w500/p.jpg")
    }

    func testStatsAndBadges() async throws {
        let backend = LocalBackend(storeURL: nil, demoUser: true, plus: true)
        let stats = StatsEngine.compute(library: try await backend.library(), progress: try await backend.progress(), reviews: try await backend.myReviews())
        XCTAssertGreaterThan(stats.episodesWatched, 50)
        XCTAssertEqual(stats.completed, 4)
        XCTAssertEqual(stats.reviews, 5)
        XCTAssertEqual(stats.ratings.count, 10)
        XCTAssertEqual(stats.months.reduce(0) { $0 + $1.episodes }, stats.yearEpisodes)
        XCTAssertNotNil(stats.topGenre)
        XCTAssertTrue(BadgeCatalog.earned(stats: stats, isPlus: true).contains("plus_member"))
        XCTAssertFalse(BadgeCatalog.earned(stats: stats, isPlus: false).contains("golden_hanbok"))
    }

    func testCommunityRulesInDemoBackend() async throws {
        let backend = LocalBackend(storeURL: nil, demoUser: false)
        _ = try await backend.signIn(email: "a@b.co", password: "secret1")
        do { _ = try await backend.createThread(boardId: "general", showId: nil, showName: nil, title: "Hello there", body: "Hi"); XCTFail() }
        catch { XCTAssertEqual(error as? BackendError, .termsNotAccepted) }
        try await backend.acceptTerms(version: Legal.termsVersion)
        do { _ = try await backend.createThread(boardId: "general", showId: nil, showName: nil, title: "Hello there", body: "what the fuck"); XCTFail() }
        catch { XCTAssertEqual(error as? BackendError, .profanity) }
        let t = try await backend.createThread(boardId: "general", showId: nil, showName: nil, title: "Hello there", body: "Loving this app")
        XCTAssertEqual(t.title, "Hello there")
        let before = try await backend.threads(boardId: nil, showId: nil).count
        let other = try await backend.threads(boardId: "general", showId: nil).first { $0.authorId != t.authorId }!
        try await backend.block(userId: other.authorId)
        let after = try await backend.threads(boardId: nil, showId: nil)
        XCTAssertLessThan(after.count, before)
        XCTAssertFalse(after.contains { $0.authorId == other.authorId })
        do { _ = try await backend.updateProfile(ProfileUpdate(nameColor: .rose)); XCTFail() }
        catch { XCTAssertEqual(error as? BackendError, .plusRequired) }
        try await backend.deleteAccount()
        let restored = await backend.restoreSession()
        XCTAssertNil(restored)
    }

    func testMockCatalog() async throws {
        let mock = MockDramaService()
        let airing = try await mock.section(.airing)
        XCTAssertFalse(airing.isEmpty)
        let detail = try await mock.detail(id: airing[0].id)
        XCTAssertNotNil(detail.nextEpisodeToAir)
        let season = try await mock.season(showId: detail.id, number: 1)
        XCTAssertEqual(season.episodes.count, detail.numberOfEpisodes)
        let found = try await mock.search("palace")
        XCTAssertEqual(found.first?.name, "The Palace Archivist")
    }
}
