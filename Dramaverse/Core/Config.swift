import Foundation

/// Keys come from Config/App.xcconfig (+ optional git-ignored Config/Secrets.xcconfig) via Info.plist.
/// Any missing key switches that feature to its offline/demo fallback.
struct AppConfig: Sendable {
    var tmdbAPIKey: String?
    var supabaseURL: URL?
    var supabaseAnonKey: String?
    var unityGameID: String?
    var forceDemo: Bool

    static let current = AppConfig(bundle: .main, arguments: ProcessInfo.processInfo.arguments)

    init(tmdbAPIKey: String?, supabaseURL: URL?, supabaseAnonKey: String?, unityGameID: String?, forceDemo: Bool = false) {
        self.tmdbAPIKey = tmdbAPIKey
        self.supabaseURL = supabaseURL
        self.supabaseAnonKey = supabaseAnonKey
        self.unityGameID = unityGameID
        self.forceDemo = forceDemo
    }

    init(bundle: Bundle, arguments: [String]) {
        func value(_ key: String) -> String? { AppConfig.clean(bundle.object(forInfoDictionaryKey: key) as? String) }
        tmdbAPIKey = value("TMDBAPIKey")
        supabaseURL = AppConfig.supabaseURL(from: value("SupabaseHost"))
        supabaseAnonKey = value("SupabaseAnonKey")
        unityGameID = value("UnityGameID")
        forceDemo = arguments.contains("-ui-scenario") || arguments.contains("-demo")
    }

    /// Empty strings and unexpanded build settings count as "not configured".
    static func clean(_ raw: String?) -> String? {
        guard let s = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !s.isEmpty,
              !s.hasPrefix("$("), !s.uppercased().contains("YOUR_") else { return nil }
        return s
    }

    /// Accepts "abcd.supabase.co" or a full https URL.
    static func supabaseURL(from host: String?) -> URL? {
        guard let host else { return nil }
        let s = host.hasPrefix("http") ? host : "https://\(host)"
        guard let url = URL(string: s), url.host != nil else { return nil }
        return url
    }

    var hasTMDB: Bool { !forceDemo && tmdbAPIKey != nil }
    var hasSupabase: Bool { !forceDemo && supabaseURL != nil && supabaseAnonKey != nil }
    var hasAds: Bool { !forceDemo && unityGameID != nil }

    static let privacyURL = URL(string: "https://peacewinup.github.io/KDramaVerse/privacy.html")!
    static let termsURL = URL(string: "https://peacewinup.github.io/KDramaVerse/terms.html")!
    static let appleEULA = URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!
    static let supportEmail = "squidsaifsupport@gmail.com"
    static let tmdbURL = URL(string: "https://www.themoviedb.org")!
}
