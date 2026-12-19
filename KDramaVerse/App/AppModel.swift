import SwiftUI
import UIKit
import UserNotifications

enum AppTab: Hashable { case home, search, community, diary, profile }

enum Route: Hashable {
    case drama(Int)
    case person(Int)
    case genre(Int, String)
    case network(Int, String)
    case review(UUID)
    case list(UUID)
    case user(UUID)
    case diary(UUID)
    case followers(UUID)
    case following(UUID)
    case thread(ForumThread)
    case board(Board)
    case showThreads(showId: Int, showName: String)
    case showReviews(showId: Int, showName: String)
    case tracking
    case status(WatchStatus)
    case stats
    case yearInReview
    case editProfile
    case settings
    case blocked
    case legal(LegalDoc)
}

/// What the log sheet opens with.
struct LogRequest: Identifiable, Hashable {
    var snapshot: DramaSnapshot
    var seasonNumber: Int?
    var episodeNumber: Int?
    var existing: LogEntry?
    var id: String { "\(snapshot.showId)-\(seasonNumber ?? 0)-\(episodeNumber ?? 0)-\(existing?.id.uuidString ?? "new")" }
}

enum HomeSegment: String, CaseIterable, Identifiable {
    case dramas, reviews, lists, boards
    var id: String { rawValue }
    var title: String { rawValue.capitalized }
}

enum LegalDoc: String, Identifiable, Hashable {
    case privacy, terms, community
    var id: String { rawValue }
    var title: String {
        switch self {
        case .privacy: "Privacy Policy"
        case .terms: "Terms of Use (EULA)"
        case .community: "Community Guidelines"
        }
    }
    var file: String {
        switch self {
        case .privacy: "privacy"
        case .terms, .community: "terms"
        }
    }
}

/// App-wide state: services, session, the signed-in user's library, and navigation.
@MainActor @Observable
final class AppModel {
    let config: AppConfig
    let catalog: any DramaService
    let backend: any Backend
    let store: SubscriptionStore
    let scenario: String?
    private let scenarioPlus: Bool

    var userID: UUID?
    var profile: Profile?
    var library: [LibraryItem] = []
    var lists: [CustomList] = []
    var progress: [EpisodeProgress] = []
    var diary: [LogEntry] = []
    var ratings: [Int: DramaRating] = [:]
    var followingIDs: Set<UUID> = []
    /// Bumped after any write that should refresh visible feeds (diary, activity, reviews).
    var revision = 0
    var acceptedTerms = false
    var errorMessage: String?
    var booted = false

    var tab: AppTab = .home
    private var lastRealTab: AppTab = .home
    var homePath = NavigationPath()
    var searchPath = NavigationPath()
    var communityPath = NavigationPath()
    var diaryPath = NavigationPath()
    var profilePath = NavigationPath()
    var communitySegment: Int = 0
    var showLogPicker = false
    var showNotifications = false
    var logRequest: LogRequest?
    var listEditor: ListDraft?
    var showPaywall = false
    var showAuth = false

    init() {
        let args = ProcessInfo.processInfo.arguments
        let config = AppConfig.current
        self.config = config
        let uiScenario = args.firstIndex(of: "-ui-scenario").flatMap { args.indices.contains($0 + 1) ? args[$0 + 1] : nil }
        let liveScenario = args.firstIndex(of: "-screenshot-live").flatMap { args.indices.contains($0 + 1) ? args[$0 + 1] : nil }
        let scenario = uiScenario ?? liveScenario
        let isLiveScreenshot = liveScenario != nil
        self.scenario = scenario
        scenarioPlus = isLiveScreenshot ? (liveScenario != "paywall") : (scenario != nil && args.contains("-plus"))
        catalog = (isLiveScreenshot || config.hasLiveCatalog) ? TVmazeClient() : MockDramaService()
        if isLiveScreenshot {
            backend = LocalBackend(storeURL: nil, demoUser: liveScenario != "onboarding", plus: scenarioPlus)
        } else if config.hasSupabase, let url = config.supabaseURL, let key = config.supabaseAnonKey {
            backend = SupabaseBackend(url: url, anonKey: key)
        } else if scenario != nil {
            backend = LocalBackend(storeURL: nil, demoUser: !args.contains("-signed-out"), plus: scenarioPlus)
        } else {
            let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            backend = LocalBackend(storeURL: dir.appendingPathComponent("dramaverse-demo.json"), demoUser: false)
        }
        store = SubscriptionStore(start: scenario == nil)
        store.onChange = { [weak self] isPlus, original in self?.plusChanged(isPlus, original) }
    }

    var isPlus: Bool { scenarioPlus || store.isPlus || profile?.isPlus == true }
    var signedIn: Bool { userID != nil }
    var isDemoBackend: Bool { !backend.isLive }
    #if DEBUG
    var showsAdPlaceholder: Bool { true }
    #else
    var showsAdPlaceholder: Bool { false }
    #endif

    // MARK: Boot

    func boot() async {
        guard !booted else { return }
        booted = true
        userID = await backend.restoreSession()
        if userID != nil { await reloadUserData() }
        applyScenario()
        if scenario == nil, config.hasAds, !isPlus {
            // Give the first screen a moment before the ATT prompt, then start Appodeal.
            try? await Task.sleep(for: .seconds(1.5))
            if !isPlus { Ads.shared.startIfNeeded(appKey: config.appodealAppKey) }
        }
    }

    func reloadUserData() async {
        guard userID != nil else { return }
        async let p = try? backend.myProfile()
        async let l = try? backend.library()
        async let c = try? backend.lists(ownerId: nil)
        async let g = try? backend.progress()
        async let r = try? backend.diary(userId: nil)
        async let t = try? backend.hasAcceptedTerms(version: Legal.termsVersion)
        profile = await p
        library = await l ?? []
        lists = await c ?? []
        progress = await g ?? []
        diary = await r ?? []
        acceptedTerms = await t ?? false
        if let me = userID { followingIDs = Set(((try? await backend.following(userId: me)) ?? []).map(\.id)) }
        if store.isPlus != (profile?.isPlus ?? false), scenario == nil { plusChanged(store.isPlus, store.originalTransactionID) }
    }

    private func plusChanged(_ isPlus: Bool, _ originalID: UInt64?) {
        guard signedIn else { return }
        Task {
            try? await backend.syncPlus(originalTransactionId: isPlus ? originalID : nil)
            profile = try? await backend.myProfile()
        }
    }

    private func applyScenario() {
        guard let scenario else { return }
        switch scenario {
        case "detail": homePath.append(Route.drama(900002))
        case "drama": homePath.append(Route.drama(43687))
        case "movie": homePath.append(Route.drama(KoreanMovieID.id(imdbNumeric: 6751668)))
        case "search", "discover", "movies-discover": tab = .search
        case "log":
            Task {
                let targetId = catalog.isLive ? 43687 : 900001
                if let d = try? await catalog.detail(id: targetId) {
                    logRequest = LogRequest(snapshot: d.snapshot, seasonNumber: nil, episodeNumber: nil,
                                            existing: LogEntry(id: UUID(), userId: userID ?? UUID(), showId: d.id, showName: d.name, posterPath: d.posterPath,
                                                               seasonNumber: nil, episodeNumber: nil, watchedOn: Date(), rating: 9, liked: true, rewatch: false,
                                                               review: catalog.isLive
                                                                   ? "Unforgettable tension from the very first episode. The production design and performances stay with you long after the finale."
                                                                   : "Every letter felt like it was written to me. The bridge scene in episode 8 is the best thing I've watched all year.",
                                                               containsSpoilers: false, tags: catalog.isLive ? ["thriller", "must watch"] : ["healing", "slow burn"], createdAt: Date()))
                }
            }
        case "diary": tab = .diary
        case "profile": tab = .profile
        case "member": tab = .profile; profilePath.append(Route.user(UUID(uuidString: "00000000-0000-0000-0000-000000000001")!))
        case "review":
            Task {
                if let r = try? await backend.popularReviews(showId: nil).first(where: { !$0.containsSpoilers }) { homePath.append(Route.review(r.id)) }
            }
        case "list":
            Task { if let l = try? await backend.popularLists(showId: nil).first { homePath.append(Route.list(l.id)) } }
        case "activity": tab = .community; communitySegment = 1
        case "community", "boards": tab = .community; communitySegment = 0
        case "thread":
            tab = .community; communitySegment = 0
            Task {
                if let t = try? await backend.threads(boardId: "drama", showId: 900001).first { homePath.append(Route.thread(t)) }
            }
        case "stats": tab = .profile; profilePath.append(Route.stats)
        case "year": tab = .profile; profilePath.append(Route.yearInReview)
        case "paywall": showPaywall = true
        case "welcome": showAuth = true
        default: break
        }
    }

    var homeSegment: HomeSegment = .dramas

    func tabChanged(to new: AppTab) {
        lastRealTab = new
    }

    func push(_ route: Route) {
        switch tab {
        case .home: homePath.append(route)
        case .search: searchPath.append(route)
        case .community: communityPath.append(route)
        case .diary: diaryPath.append(route)
        case .profile: profilePath.append(route)
        }
    }

    // MARK: Actions

    func run(_ work: @escaping @MainActor () async throws -> Void) {
        Task {
            do { try await work() } catch { errorMessage = error.localizedDescription }
        }
    }

    func requireSignIn() -> Bool {
        if signedIn { return true }
        showAuth = true
        return false
    }

    func didSignIn(_ id: UUID) async {
        userID = id
        showAuth = false
        await reloadUserData()
    }

    func signOut() async {
        try? await backend.signOut()
        userID = nil
        profile = nil
        library = []; lists = []; progress = []; diary = []; ratings = [:]; followingIDs = []
        acceptedTerms = false
        profilePath = NavigationPath()
    }

    func deleteAccount() async throws {
        try await backend.deleteAccount()
        await signOut()
    }

    func status(for showId: Int) -> WatchStatus? { library.first { $0.showId == showId }?.status }

    func setStatus(_ status: WatchStatus?, _ snapshot: DramaSnapshot) {
        guard requireSignIn() else { return }
        let wasEmptyWatching = !library.contains { $0.status == .watching }
        run {
            try await self.backend.setStatus(status, for: snapshot)
            self.library = try await self.backend.library()
            if status == .watching, wasEmptyWatching { await self.enableEpisodeAlerts(prompt: true) }
        }
    }

    func isWatched(episodeNumber: Int, season: Int, showId: Int) -> Bool {
        progress.contains { $0.showId == showId && $0.seasonNumber == season && $0.episodeNumber == episodeNumber }
    }

    func watched(showId: Int) -> [EpisodeProgress] { progress.filter { $0.showId == showId } }

    func isWatched(_ e: Episode, showId: Int) -> Bool {
        progress.contains { $0.showId == showId && $0.seasonNumber == e.seasonNumber && $0.episodeNumber == e.episodeNumber }
    }

    func toggleWatched(_ episodes: [Episode], snapshot: DramaSnapshot, watched: Bool) {
        guard requireSignIn(), let season = episodes.first?.seasonNumber else { return }
        run {
            try await self.backend.setWatched(showId: snapshot.showId, season: season, episodes: episodes.map(\.episodeNumber),
                                              runtime: episodes.first?.runtime ?? snapshot.runtimeMinutes, watched: watched)
            self.progress = try await self.backend.progress()
            if watched, self.status(for: snapshot.showId) == nil || self.status(for: snapshot.showId) == .planToWatch {
                try await self.backend.setStatus(.watching, for: snapshot)
                self.library = try await self.backend.library()
            }
        }
    }

    // MARK: Diary, ratings & social

    func openLog(_ snapshot: DramaSnapshot, season: Int? = nil, episode: Int? = nil, existing: LogEntry? = nil) {
        guard requireSignIn() else { return }
        let request = LogRequest(snapshot: snapshot, seasonNumber: season, episodeNumber: episode, existing: existing)
        if showLogPicker {
            // Let the picker sheet finish dismissing before presenting the log sheet.
            showLogPicker = false
            Task { try? await Task.sleep(for: .milliseconds(500)); self.logRequest = request }
        } else {
            logRequest = request
        }
    }

    func didSaveLog(_ entry: LogEntry) async {
        diary = (try? await backend.diary(userId: nil)) ?? diary
        library = (try? await backend.library()) ?? library
        if let r = try? await backend.myRating(showId: entry.showId) { ratings[entry.showId] = r }
        revision += 1
    }

    func refreshRating(_ showId: Int) async {
        guard signedIn else { return }
        ratings[showId] = (try? await backend.myRating(showId: showId)) ?? DramaRating(showId: showId, rating: nil, liked: false)
    }

    func setRating(_ snapshot: DramaSnapshot, rating: Int?, liked: Bool) {
        guard requireSignIn() else { return }
        ratings[snapshot.showId] = DramaRating(showId: snapshot.showId, rating: rating, liked: liked)
        run {
            try await self.backend.setRating(snapshot, rating: rating, liked: liked)
            self.revision += 1
        }
    }

    func setFollowing(_ userId: UUID, _ follow: Bool) {
        guard requireSignIn() else { return }
        if follow { followingIDs.insert(userId) } else { followingIDs.remove(userId) }
        run {
            try await self.backend.setFollowing(userId: userId, following: follow)
            self.revision += 1
        }
    }

    func reloadLists() async { lists = (try? await backend.lists(ownerId: nil)) ?? lists }

    func newList(with snapshot: DramaSnapshot? = nil) {
        guard requireSignIn() else { return }
        listEditor = ListDraft(id: nil, name: "", emoji: nil, description: "", ranked: false, isPublic: true,
                               entries: snapshot.map { [ListEntry(snapshot: $0, position: 1, note: "")] } ?? [])
    }

    func editList(_ list: CustomList) {
        listEditor = ListDraft(id: list.id, name: list.name, emoji: list.emoji, description: list.description, ranked: list.ranked,
                               isPublic: list.isPublic, entries: list.sortedEntries)
    }

    var stats: WatchStats {
        StatsEngine.compute(library: library, progress: progress, logs: diary, ratings: Array(ratings.values))
    }

    var allBadges: [BadgeInfo] {
        let ids = Set((profile?.badges ?? []) + BadgeCatalog.earned(stats: stats, isPlus: isPlus, logCount: diary.count,
                                                                    publicLists: lists.filter(\.isPublic).count))
        return BadgeCatalog.all.filter { ids.contains($0.id) }
    }

    // MARK: Push

    func enableEpisodeAlerts(prompt: Bool) async {
        guard scenario == nil else { return }
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        var granted = settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional
        if !granted && prompt && settings.authorizationStatus == .notDetermined {
            granted = (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
        }
        if granted { UIApplication.shared.registerForRemoteNotifications() }
    }

    func registerDeviceToken(_ token: Data) {
        let hex = token.map { String(format: "%02x", $0) }.joined()
        #if DEBUG
        let sandbox = true
        #else
        let sandbox = false
        #endif
        guard signedIn else { return }
        Task { try? await backend.registerDevice(token: hex, sandbox: sandbox) }
    }
}
