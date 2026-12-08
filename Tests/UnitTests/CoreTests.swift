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
        let stats = StatsEngine.compute(library: try await backend.library(), progress: try await backend.progress(), logs: try await backend.diary(userId: nil))
        XCTAssertGreaterThan(stats.episodesWatched, 50)
        XCTAssertEqual(stats.completed, 4)
        XCTAssertEqual(stats.reviews, 6)
        XCTAssertNotNil(stats.averageRating)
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

    func testDiaryLoggingAndSocial() async throws {
        let backend = LocalBackend(storeURL: nil, demoUser: false)
        let me = try await backend.signIn(email: "fan@b.co", password: "secret1")
        let snap = try await MockDramaService().detail(id: 900004).snapshot
        // Episode log: no rating change for the series, hearts the drama.
        let ep = try await backend.saveLog(LogDraft(snapshot: snap, seasonNumber: 1, episodeNumber: 3, watchedOn: Date(), rating: 7, liked: true,
                                                    rewatch: false, review: "", containsSpoilers: false, tags: ["Cozy", "cozy", " "]))
        XCTAssertEqual(ep.scopeLabel, "S1 · E3")
        XCTAssertEqual(ep.tags, ["cozy"])
        var rating = try await backend.myRating(showId: snap.showId)
        XCTAssertEqual(rating?.liked, true)
        XCTAssertNil(rating?.rating)
        // Whole-series log with half-star rating sets the drama rating and completes it.
        try await backend.acceptTerms(version: Legal.termsVersion)
        let series = try await backend.saveLog(LogDraft(snapshot: snap, seasonNumber: nil, episodeNumber: nil, watchedOn: Date(), rating: 9, liked: false,
                                                        rewatch: true, review: "Loved the snowy inn.", containsSpoilers: true, tags: []))
        rating = try await backend.myRating(showId: snap.showId)
        XCTAssertEqual(rating?.rating, 9)
        XCTAssertEqual(rating?.liked, true)
        let lib = try await backend.library()
        XCTAssertEqual(lib.first { $0.showId == snap.showId }?.status, .completed)
        do { _ = try await backend.saveLog(LogDraft(snapshot: snap, seasonNumber: nil, episodeNumber: nil, watchedOn: Date(), rating: 11, liked: false,
                                                    rewatch: false, review: "", containsSpoilers: false, tags: [])); XCTFail() } catch {}
        do { _ = try await backend.saveLog(LogDraft(snapshot: snap, seasonNumber: nil, episodeNumber: nil, watchedOn: Date(), rating: nil, liked: false,
                                                    rewatch: false, review: "this is shit", containsSpoilers: false, tags: [])); XCTFail() }
        catch { XCTAssertEqual(error as? BackendError, .profanity) }
        let diary = try await backend.diary(userId: nil)
        XCTAssertEqual(diary.count, 2)
        XCTAssertEqual(StatsEngine.groupedByMonth(diary).count, 1)
        let hist = try await backend.histogram(showId: snap.showId)
        XCTAssertGreaterThan(hist.total, 0)

        // Follow + activity + comments
        let mina = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!
        try await backend.setFollowing(userId: mina, following: true)
        let summary = try await backend.member(userId: mina)
        XCTAssertTrue(summary.isFollowing)
        XCTAssertEqual(summary.favorites.count, 4)
        let friends = try await backend.activity(.friends)
        XCTAssertFalse(friends.isEmpty)
        XCTAssertTrue(friends.allSatisfy { $0.actorId == mina })
        let you = try await backend.activity(.you)
        XCTAssertTrue(you.contains { $0.kind == .reviewed })
        let popular = try await backend.popularReviews(showId: nil)
        XCTAssertFalse(popular.isEmpty)
        let c = try await backend.addComment(target: .log, id: popular[0].id, body: "So true")
        XCTAssertEqual(c.authorId, me)
        try await backend.setLike(target: .log, id: popular[0].id, liked: true)
        let liked = try await backend.log(id: popular[0].id)
        XCTAssertEqual(liked?.likedByMe, true)
        do { try await backend.setFollowing(userId: me, following: true); XCTFail() } catch {}
        // Blocking hides their reviews
        try await backend.block(userId: popular[0].userId)
        let after = try await backend.popularReviews(showId: nil)
        XCTAssertFalse(after.contains { $0.userId == popular[0].userId })
        _ = series
    }

    func testListsRankedWithNotes() async throws {
        let backend = LocalBackend(storeURL: nil, demoUser: true)
        let mock = MockDramaService()
        let a = try await mock.detail(id: 900001).snapshot, b = try await mock.detail(id: 900002).snapshot
        let list = try await backend.saveList(ListDraft(id: nil, name: "My top", emoji: nil, description: "Best ever", ranked: true, isPublic: false,
                                                        entries: [ListEntry(snapshot: b, position: 9, note: "Number one"), ListEntry(snapshot: a, position: 1, note: "")]))
        XCTAssertEqual(list.sortedEntries.map(\.snapshot.showId), [900002, 900001])
        XCTAssertEqual(list.sortedEntries.first?.note, "Number one")
        let public_ = try await backend.popularLists(showId: nil)
        XCTAssertFalse(public_.contains { $0.id == list.id }, "private lists never appear publicly")
        let popular = try await backend.popularLists(showId: 900002)
        XCTAssertTrue(popular.allSatisfy { $0.entries.contains { $0.snapshot.showId == 900002 } })
        XCTAssertEqual(Stars.text(7), "★★★½")
        XCTAssertEqual(Stars.label(10), "5 stars")
        XCTAssertEqual(RatingHistogram(counts: [0, 0, 0, 0, 0, 0, 0, 0, 2, 0], likes: 0, watched: 2).average, 4.5)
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
        let people = try await mock.searchPeople("han")
        XCTAssertFalse(people.isEmpty)
        let person = try await mock.person(id: people[0].id)
        XCTAssertFalse(person.dramas.isEmpty)
        let byNet = try await mock.byNetwork(mock.networks[0].id)
        XCTAssertFalse(byNet.isEmpty)
    }
}
