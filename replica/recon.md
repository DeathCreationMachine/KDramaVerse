# Recon: reference social-diary app (iOS) → KDramaVerse

Clean-room. Sources: the public App Store listing (id1054271011, SA storefront, read 2026-12-08) and general public knowledge of how
social film-diary apps work. No account, no source code, no private APIs, no screenshots copied into the app.
Name, logo, three-dot mark and green/orange/blue palette are the original's trade dress and are **not** used.
KDramaVerse keeps its plum/rose identity and original icon (Guideline 4.1).

## Scope
Platform: iOS (iPhone). Slice: the core loop **log → rate/review → share → follow → discover**, adapted from films to K-dramas
(series + per-episode logging). Audience: K-drama fans.

## Sources
| source | url | gives |
|---|---|---|
| App Store listing | https://apps.apple.com/sa/app/letterboxd/id1054271011 | feature list: log with date/rating/review/tags; film info with cast, popular lists & reviews; rate/like/watchlist/mark watched; filterable activity feed; comment on reviews & lists; create/edit lists; member profiles (films, reviews, diary, tags, stats); follow; search films/content/people; Pro: annual + all-time stats, no ads |
| Reviews on listing | same | users want TV series (we are series-first: our angle) ; follow button friction |

## Screens
| ID | screen | how to get there | purpose |
|---|---|---|---|
| S01 | Home · Dramas | tab 1 | popular this week, trending with friends, new episodes airing, genres, networks |
| S02 | Home · Reviews | tab 1 segment | popular reviews this week |
| S03 | Home · Lists | tab 1 segment | popular lists |
| S04 | Home · Boards | tab 1 segment | community boards (kept from v1) |
| S05 | Drama page | any poster | backdrop, actions (watched/like/watchlist), rate, log, histogram, cast, episodes, popular reviews, lists, discussion |
| S06 | Log sheet | + tab / drama page | date watched, half-star rating, like, rewatch, review, spoiler, tags, series or episode |
| S07 | Review page | review row | full review, like, comments, share card, report/block |
| S08 | List page | list row | ranked/unranked entries with notes, like, comments, share |
| S09 | List editor | new list / edit | name, description, ranked, public, add/reorder/notes |
| S10 | Activity | tab 4 | Friends / You / Incoming |
| S11 | Search | tab 2 | dramas, people, members; browse when empty |
| S12 | Person page | cast / search | their K-dramas |
| S13 | Member profile | tab 5 / any name | top 4, recent activity, stats, followers/following, tabs |
| S14 | Diary | profile tab | entries grouped by month |
| S15 | Year in Review | profile | Plus-only extended stats |
| S16 | Followers / following | profile counts | member lists |
| S17 | Paywall, settings, auth, legal | | kept from v1 |

## Flows
- F01 Log a drama: + → search → pick → log sheet → save (4 taps happy path) → appears in diary + friends' activity.
- F02 Log an episode: drama page → episode row → log → save.
- F03 Review & share: log with review → review page → share card.
- F04 Follow & feed: search member → profile → follow → Activity shows their logs.
- F05 Make a ranked list: profile → Lists → new → add dramas, notes, reorder → share.
- F06 Discover: Home → genre/network/actor → drama page → watchlist.
- F07 Social: like a review, comment, report a comment, block user.

## Inferred data model
LogEntry(user, show, season?/episode?, watched_on, rating 0.5–5, liked, rewatch, review, spoiler, tags) ·
DramaRating(user, show, rating, liked) · Follow(follower, followee) · Comment(target log|list, author, body) ·
Like(user, target) · List(owner, name, description, ranked, public) + ListEntry(position, note) · Favorite(user, position 1–4, show) ·
Activity(actor, kind, subject user, show, target). Confidence: high (all visible in the listing's feature text).

## Not cloned (skip)
The original's catalog, members and content; streaming-service filters (JustWatch partnership); poster/backdrop customization (Patron);
Apple TV / iPad apps; video rentals.

## Size
~17 screens, 7 flows, 9 entities. Hard parts: activity feed fan-out, offline demo mode parity, share-card rendering. Size: M.
