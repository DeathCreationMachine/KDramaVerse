# KDramaVerse

Native iOS K-drama tracker (SwiftUI, Swift 6, iOS 18+, iPhone-only). Working repo name: Dramaverse; app name: **KDramaVerse**.
Bundle ID `com.khalidsaif.dramaverse` (not registered yet).

**Metadata only:** show info comes from TMDB; the app never hosts, streams or links to video.

## Features
- Searchable Korean-language TV catalog (TMDB `with_original_language=ko`): trending, airing this week, top rated, genres, details, cast, seasons and episodes with air dates.
- Accounts (Supabase Auth: Sign in with Apple + email), in-app account deletion.
- Lists: Watching, Plan to Watch, Completed, Dropped plus custom lists; per-episode progress.
- Ratings (1–10) and reviews with spoiler flag.
- New-episode push alerts (Edge Function `episode-notifier` + pg_cron, APNs).
- Community boards (general + per-drama threads, replies, likes) with Guideline 1.2 safety: Terms/EULA gate, report, block, profanity filter (client + DB trigger), moderation queue, auto-hide at 3 reports.
- Profile customization: photo avatar (free), GIF avatar + animated aura frames + username colors (Plus), earned + Plus-exclusive badges.
- **KDramaVerse Plus** auto-renewable subscription (`com.khalidsaif.dramaverse.plus.monthly` $2.99, `.plus.yearly` $19.99): no ads, extended stats (Swift Charts), badges, colors, GIF avatars.
- Unity Ads 4.22.0 banner (UADSBannerAd API), ATT before init, never started for Plus.

## Keys (all optional; each missing one falls back to demo mode)
`Config/App.xcconfig` includes git-ignored `Config/Secrets.xcconfig` (see `Config/Secrets.example.xcconfig`):
`TMDB_API_KEY`, `SUPABASE_HOST` (bare host), `SUPABASE_ANON_KEY`, `UNITY_GAME_ID`.
Without them: sample catalog with a "Demo catalog" notice, on-device demo backend, ad placeholder (Debug only).

## Build / CI
`xcodegen generate`. CI (macOS) runs on manual dispatch or commits containing `[ci]`: build, unit + UI tests (screenshots), Release launch smoke test.
`swift test` on Linux type-checks and tests `Dramaverse/Core` (models, TMDB, Supabase backend, filters, stats).
TestFlight: manual `testflight.yml` (needs ASC + signing secrets and an App Store profile named `dramaverse AppStore CI`).

## Backend
`supabase/migrations` (schema, RLS, storage, cron) and `supabase/functions` (`episode-notifier`, `delete-account`, `sync-plus`).
Secrets for functions: `supabase/functions/.env.example`.
