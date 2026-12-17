import Foundation

/// Client-side profanity filter (App Store Guideline 1.2). The server repeats the check with the
/// `banned_terms` table, so the list can be extended without an app update.
struct ProfanityFilter: Sendable {
    static let shared = ProfanityFilter()

    /// Kept short and generic on purpose; extend server-side.
    let terms: Set<String> = [
        "fuck", "fucker", "fucking", "motherfucker", "shit", "bullshit", "bitch", "bastard", "asshole", "dick", "cunt",
        "pussy", "whore", "slut", "faggot", "fag", "retard", "nigger", "nigga", "chink", "spic", "kike", "twat",
        "wanker", "cocksucker", "dickhead", "porn",
        // Korean
        "씨발", "시발", "개새끼", "병신", "좆", "지랄", "썅", "미친놈", "니미",
    ]

    private static let leet: [Character: Character] = ["0": "o", "1": "i", "!": "i", "3": "e", "4": "a", "@": "a", "5": "s", "$": "s", "7": "t", "+": "t"]

    func normalize(_ text: String) -> String {
        String(text.lowercased().map { Self.leet[$0] ?? $0 })
    }

    func containsProfanity(_ text: String) -> Bool {
        let norm = normalize(text)
        // 1) Whole-word match.
        let words = norm.split { !$0.isLetter }.map(String.init)
        if words.contains(where: terms.contains) { return true }
        // 2) Collapsed text ("f.u.c.k", "f u c k") for Latin terms of 4+ letters, and substring for Hangul terms.
        let tokens = norm.split(whereSeparator: \.isWhitespace).map { String($0.filter(\.isLetter)) }
        for term in terms {
            let isHangul = term.unicodeScalars.contains { (0xAC00...0xD7A3).contains($0.value) }
            if isHangul, norm.contains(term) { return true }
            if !isHangul, tokens.contains(where: { $0 == term || (term.count >= 5 && $0.contains(term)) }) { return true }
        }
        // 3) Spaced-out single letters: "f u c k".
        let singles = norm.split(whereSeparator: \.isWhitespace).filter { $0.count == 1 }.map(String.init).joined()
        return singles.count >= 4 && terms.contains { singles.contains($0) && $0.count >= 4 }
    }

    func mask(_ text: String) -> String {
        text.split(separator: " ", omittingEmptySubsequences: false).map { word in
            containsProfanity(String(word)) ? String(repeating: "•", count: word.count) : String(word)
        }.joined(separator: " ")
    }
}
