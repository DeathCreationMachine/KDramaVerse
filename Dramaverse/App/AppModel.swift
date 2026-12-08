import SwiftUI
import UIKit
import UserNotifications

enum AppTab: Hashable { case discover, library, community, profile }

enum Route: Hashable {
    case drama(Int)
    case thread(ForumThread)
    case board(Board)
    case showThreads(showId: Int, showName: String)
    case list(UUID)
    case status(WatchStatus)
    case stats
    case editProfile
    case settings
    case blocked
    case legal(LegalDoc)
    case user(UUID)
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
    var myReviews: [Review] = []
    var acceptedTerms = false
    var errorMessage: String?
    var booted = false

    var tab: AppTab = .discover
    var discoverPath = NavigationPath()
    var libraryPath = NavigationPath()
    var communityPath = NavigationPath()
    var profilePath = NavigationPath()
    var showPaywall = false
    var showAuth = false

    init() {
        let args = ProcessInfo.processInfo.arguments
        let config = AppConfig.current
        self.config = config
        let scenario = args.firstIndex(of: "-ui-scenario").flatMap { args.indices.contains($0 + 1) ? args[$0 + 1] : nil }
        self.scenario = scenario
        scenarioPlus = scenario != nil && args.contains("-plus")
        catalog = config.hasTMDB ? TMDBClient(apiKey: config.tmdbAPIKey!) : MockDramaService()
        if config.hasSupabase, let url = config.supabaseURL, let key = config.supabaseAnonKey {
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
            // Give the first screen a moment before the ATT prompt, then start Unity Ads.
            try? await Task.sleep(for: .seconds(1.5))
            if !isPlus { Ads.shared.startIfNeeded(gameID: config.unityGameID) }
        }
    }

    func reloadUserData() async {
        guard userID != nil else { return }
        async let p = try? backend.myProfile()
        async let l = try? backend.library()
        async let c = try? backend.customLists()
        async let g = try? backend.progress()
        async let r = try? backend.myReviews()
        async let t = try? backend.hasAcceptedTerms(version: Legal.termsVersion)
        profile = await p
        library = await l ?? []
        lists = await c ?? []
        progress = await g ?? []
        myReviews = await r ?? []
        acceptedTerms = await t ?? false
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
        case "detail": discoverPath.append(Route.drama(900001))
        case "search": break
        case "library": tab = .library
        case "community": tab = .community
        case "thread":
            tab = .community
            Task {
                if let t = try? await backend.threads(boardId: "drama", showId: 900001).first { communityPath.append(Route.thread(t)) }
            }
        case "profile": tab = .profile
        case "stats": tab = .profile; profilePath.append(Route.stats)
        case "paywall": showPaywall = true
        default: break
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
        library = []; lists = []; progress = []; myReviews = []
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

    func myReview(showId: Int) -> Review? { myReviews.first { $0.showId == showId } }

    var stats: WatchStats { StatsEngine.compute(library: library, progress: progress, reviews: myReviews) }

    var allBadges: [BadgeInfo] {
        let ids = Set((profile?.badges ?? []) + BadgeCatalog.earned(stats: stats, isPlus: isPlus))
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
