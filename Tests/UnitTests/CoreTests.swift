import Foundation
import XCTest
#if canImport(KDramaVerseCore)
@testable import KDramaVerseCore
#else
@testable import KDramaVerse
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
        XCTAssertNil(AppConfig.clean("$(SUPABASE_HOST)"))
        XCTAssertNil(AppConfig.clean("YOUR_KEY_HERE"))
        XCTAssertEqual(AppConfig.clean(" abc "), "abc")
        XCTAssertEqual(AppConfig.supabaseURL(from: "xyz.supabase.co")?.absoluteString, "https://xyz.supabase.co")
        let empty = AppConfig(supabaseURL: nil, supabaseAnonKey: nil, appodealAppKey: nil)
        XCTAssertTrue(empty.hasLiveCatalog)
        XCTAssertFalse(empty.hasSupabase || empty.hasAds)
        XCTAssertNil(AppConfig.clean("$(APPODEAL_APP_KEY)"))
        XCTAssertTrue(AppConfig(supabaseURL: nil, supabaseAnonKey: nil, appodealAppKey: "abc123").hasAds)
        XCTAssertFalse(AppConfig(supabaseURL: nil, supabaseAnonKey: nil, appodealAppKey: "abc123", forceDemo: true).hasAds)
    }

    func testTVmazeMapping() throws {
        let showJSON = """
        {"id":42756,"name":"Crash Landing on You","type":"Scripted","language":"Korean","genres":["Drama","Comedy","Romance"],
         "status":"Ended","runtime":100,"averageRuntime":101,"premiered":"2019-12-14","ended":"2020-02-16",
         "rating":{"average":8.0},"weight":90,"network":{"id":280,"name":"tvN","country":{"name":"Korea, Republic of","code":"KR"}},
         "webChannel":null,"image":{"medium":"https://static.tvmaze.com/m.jpg","original":"https://static.tvmaze.com/o.jpg"},
         "summary":"<p><b>Crash Landing</b> follows a heiress &amp; an officer.</p>",
         "_embedded":{
           "cast":[{"person":{"id":82381,"name":"Hyun Bin","image":{"medium":"https://static.tvmaze.com/h.jpg"}},"character":{"id":1,"name":"Ri Jung Hyuk"}},
                   {"person":{"id":82381,"name":"Hyun Bin"},"character":{"name":"Dup"}}],
           "seasons":[{"id":97764,"number":1,"name":"","episodeOrder":16,"premiereDate":"2019-12-14","image":{"medium":"https://static.tvmaze.com/s.jpg"}}],
           "akas":[{"name":"Love's Emergency Landing","country":null},{"name":"사랑의 불시착","country":{"code":"KR"}}],
           "images":[{"type":"background","main":false,"resolutions":{"original":{"url":"https://static.tvmaze.com/bg.jpg"}}}]}}
        """
        let episodesJSON = """
        [{"id":1,"name":"Episode 1","season":1,"number":1,"type":"regular","airdate":"2019-12-14","airstamp":"2019-12-14T12:00:00+00:00","runtime":100,"summary":"<p>Hi</p>"},
         {"id":2,"name":"Episode 2","season":1,"number":2,"type":"regular","airdate":"2019-12-15","airstamp":"2019-12-15T12:00:00+00:00","runtime":100},
         {"id":3,"name":"Episode 3","season":1,"number":3,"type":"regular","airdate":"2030-01-01","airstamp":"2030-01-01T12:00:00+00:00"},
         {"id":4,"name":"Special","season":1,"number":null,"type":"insignificant_special","airdate":"2020-01-01"}]
        """
        let show = try TVmazeClient.makeDecoder().decode(TVShow.self, from: Data(showJSON.utf8))
        let eps = try TVmazeClient.makeDecoder().decode([TVEpisode].self, from: Data(episodesJSON.utf8))
        let d = TVmazeMapper.detail(show, episodes: eps, now: Date(timeIntervalSince1970: 1_800_000_000))   // Jan 2027
        XCTAssertTrue(show.isKorean)
        XCTAssertEqual(d.originalName, "사랑의 불시착")
        XCTAssertEqual(d.overview, "Crash Landing follows a heiress & an officer.")
        XCTAssertEqual(d.runtimeMinutes, 101)
        XCTAssertEqual(d.realSeasons.count, 1)
        XCTAssertEqual(d.realSeasons.first?.name, "Season 1")
        XCTAssertEqual(d.numberOfEpisodes, 3)          // special excluded
        XCTAssertEqual(d.lastEpisodeToAir?.episodeNumber, 2)
        XCTAssertEqual(d.nextEpisodeToAir?.episodeNumber, 3)
        XCTAssertEqual(d.credits?.cast.count, 1)       // duplicate person removed
        XCTAssertEqual(d.credits?.cast.first?.character, "Ri Jung Hyuk")
        XCTAssertEqual(d.year, "2019")
        XCTAssertEqual(d.status, "Ended")
        XCTAssertEqual(d.voteAverage, 8.0)
        XCTAssertEqual(d.backdropPath, "https://static.tvmaze.com/bg.jpg")
        XCTAssertEqual(Set(d.genres.map(\.name)), ["Drama", "Comedy", "Romance"])
        XCTAssertEqual(TVmazeMapper.season(1, showId: 42756, episodes: eps).episodes.map(\.episodeNumber), [1, 2, 3])
        XCTAssertEqual(ShowImage.url("https://static.tvmaze.com/m.jpg")?.absoluteString, "https://static.tvmaze.com/m.jpg")
        XCTAssertNil(ShowImage.url("/p.jpg"))
        XCTAssertEqual(TVmazeMapper.drama(show).originalLanguage, "ko")
    }

    func testScheduleDecodingBothShapes() throws {
        let json = """
        [{"id":1,"show":{"id":10,"name":"A","language":"Korean","type":"Scripted"}},
         {"id":2,"_embedded":{"show":{"id":11,"name":"B","language":"Korean","type":"Scripted"}}}]
        """
        let rows = try JSONDecoder().decode([TVScheduleItem].self, from: Data(json.utf8))
        XCTAssertEqual(rows.compactMap(\.resolvedShow).map(\.id), [10, 11])
    }

    func testBundledSeed() {
        let shows = KDramaSeed.shows
        XCTAssertGreaterThan(shows.count, 100)
        XCTAssertEqual(Set(shows.map(\.id)).count, shows.count)
        XCTAssertTrue(shows.allSatisfy { $0.poster?.hasPrefix("https://") == true })
        XCTAssertFalse(KDramaSeed.byRating.isEmpty)
        XCTAssertFalse(KDramaSeed.byPopularity.filter { $0.genreIds.contains(18) }.isEmpty)
        XCTAssertFalse(KDramaSeed.byPopularity.filter { KoreanNetworks.matches(1, name: $0.network) }.isEmpty)
    }

    func testGenreAndNetworkMapping() {
        XCTAssertEqual(GenreCatalog.ids(["Drama", "Science-Fiction", "Fantasy", "Nope"]), [18, 10765])
        XCTAssertTrue(KoreanNetworks.matches(9, name: "ENA"))
        XCTAssertFalse(KoreanNetworks.matches(9, name: "Channel Nine"))
        XCTAssertTrue(KoreanNetworks.matches(3, name: "KBS2"))
    }

    func testRequestURLEncoding() {
        let url = TVmazeTransport.url("/shows/1", [("embed[]", "cast"), ("embed[]", "seasons")])
        XCTAssertEqual(url.host, "api.tvmaze.com")
        XCTAssertEqual(url.path, "/shows/1")
        XCTAssertEqual(URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.map(\.name), ["embed[]", "embed[]"])
    }

    /// Opt-in network test: `TVMAZE_LIVE=1 swift test --filter testLiveTVmaze`.
    func testLiveTVmaze() async throws {
        guard ProcessInfo.processInfo.environment["TVMAZE_LIVE"] == "1" else { throw XCTSkip("set TVMAZE_LIVE=1 to hit api.tvmaze.com") }
        let client = TVmazeClient(transport: TVmazeTransport(useDisk: false))
        let found = try await client.search("crash landing on you")
        XCTAssertTrue(found.contains { $0.id == 42756 })
        let d = try await client.detail(id: 42756)
        XCTAssertEqual(d.numberOfEpisodes, 16)
        XCTAssertEqual(d.originalName, "사랑의 불시착")
        XCTAssertFalse(d.credits?.cast.isEmpty ?? true)
        XCTAssertNotNil(d.backdropPath)
        let season = try await client.season(showId: 42756, number: 1)
        XCTAssertEqual(season.episodes.count, 16)
        let airing = try await client.section(.airing)
        print("airing:", airing.map(\.name))
        XCTAssertFalse(airing.isEmpty)
        let people = try await client.searchPeople("Hyun Bin")
        let pid = try XCTUnwrap(people.first?.id)
        let p = try await client.person(id: pid)
        XCTAssertFalse(p.dramas.isEmpty)
        print("person dramas:", p.dramas.prefix(5).map(\.name), p.placeOfBirth ?? "-")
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

    func testKoreanMovieIDRangeAndMapping() async throws {
        // Every movie ID must fit cleanly inside PostgreSQL integer (int4, max 2_147_483_647)
        XCTAssertGreaterThanOrEqual(KoreanMovieSeed.all.count, 25)
        var seen = Set<Int>()
        for entry in KoreanMovieSeed.all {
            XCTAssertTrue(KoreanMovieID.isMovie(entry.id))
            XCTAssertLessThan(entry.id, Int(Int32.max))
            XCTAssertTrue(seen.insert(entry.id).inserted, "Duplicate movie ID: \(entry.id)")
            XCTAssertTrue(entry.drama.isMovie)
            XCTAssertTrue(entry.detail.isMovie)
            XCTAssertTrue(entry.detail.snapshot.isMovie)
            XCTAssertTrue(entry.posterPath.hasPrefix("https://"))
            XCTAssertFalse(entry.overview.lowercased().hasPrefix("duplicate:"))
        }
        // Round-trip IMDb tag
        let parasiteId = KoreanMovieID.id(imdbNumeric: 6751668)
        XCTAssertEqual(KoreanMovieID.imdbTag(from: parasiteId), "tt6751668")

        // Offline JSON suggestion parsing
        let sampleJSON = """
        {"d":[
          {"id":"tt9991234","l":"Sample Korean Film","qid":"movie","s":"Actor A, Actor B","y":2025,
           "i":{"imageUrl":"https://m.media-amazon.com/images/M/test._V1_.jpg"}},
          {"id":"tt9991235","l":"Ignored TV Show","qid":"tvSeries","s":"Actor C","y":2025}
        ]}
        """
        let parsed = KoreanMovieService.parseSuggestionJSON(Data(sampleJSON.utf8))
        XCTAssertEqual(parsed.count, 1)
        XCTAssertEqual(parsed[0].drama.name, "Sample Korean Film")
        XCTAssertTrue(parsed[0].drama.isMovie)
        XCTAssertEqual(parsed[0].drama.posterPath, "https://m.media-amazon.com/images/M/test._V1_UX600_.jpg")
        XCTAssertEqual(parsed[0].cast, ["Actor A", "Actor B"])

        // Mock catalog demo movies
        let mock = MockDramaService()
        let mockMovies = try await mock.section(.movies)
        XCTAssertEqual(mockMovies.count, 4)
        XCTAssertTrue(mockMovies.allSatisfy(\.isMovie))
        let detail = try await mock.detail(id: mockMovies[0].id)
        XCTAssertTrue(detail.isMovie)
        XCTAssertEqual(detail.numberOfEpisodes, 0)
        XCTAssertNotNil(detail.director)

        // KDramaSeed has zero "Duplicate:" synopses and TVmazeMapper strips them
        XCTAssertFalse(KDramaSeed.shows.contains { $0.overview.lowercased().hasPrefix("duplicate:") })
        XCTAssertEqual(TVmazeMapper.plain("<p>Duplicate: https://www.tvmaze.com/shows/1</p>"), "")
        XCTAssertTrue(TVmazeMapper.isDuplicateSummary("<p>Duplicate: https://www.tvmaze.com/shows/1</p>"))
    }
}
