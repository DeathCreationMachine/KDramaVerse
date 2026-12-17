# KDramaVerse v2 architecture (Letterboxd-style IA, original trade dress)

- **Client:** SwiftUI, Swift 6, iOS 18+, iPhone. Five tabs: Home, Search, Log (+), Activity, Profile. Each tab has its own NavigationStack driven by `Route`.
- **Core (Linux-testable):**
  - Models, StatsEngine (diary by month, Year in Review).
  - `Backend` protocol with two implementations: `LocalBackend` (demo seed and UI tests) and `SupabaseBackend`.
  - TMDB `DramaService` (with `MockCatalog` as fallback).
- **Supabase** (`supabase/migrations/20261208000004_social.sql`):
  - Tables: log_entries, drama_ratings, follows, favorites, comments and activities. Lists gain ranking, notes and visibility.
  - Each table has RLS, plus counter guards, block-aware visibility and auto-hide at 3 reports.
  - RPCs: rating_histogram, member_summary, friends_trending.
- **Kept from v1:** boards with moderation, Plus (StoreKit 2), ads behind ATT (now Appodeal), and push.
- **Share cards:** an `ImageRenderer` render of a 1080×1350 card for logs and lists, shared with `ShareLink`.
- **Trade dress:**
  - Plum/rose palette (tokens.json, contrast AA pass), original icon, star/heart glyphs from SF Symbols.
  - No Letterboxd name, logo or colors anywhere.
