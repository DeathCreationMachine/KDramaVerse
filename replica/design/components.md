# Components (KDramaVerse primitives, SwiftUI)
- **PosterView**: TMDB poster or original generated poster; sizes 34/52/64/86/110/124 pt; 2:3; radius md; long titles truncate.
- **StarRating** (display): 0.5–5 in half steps from rating10 (1–10); star colour `star`; a11y label "3.5 stars".
- **StarPicker** (input): drag/tap across 5 stars, half-star precision, clear by tapping the same value; a11y adjustable.
- **LikeHeart**: toggle, `like` colour when on; count optional.
- **LogRow** / **DiaryRow**: day number, poster, title, stars, heart, rewatch ↻, review ≡ indicators.
- **ReviewCard**: avatar, name (Plus colour), stars, spoiler gate, excerpt, likes/comments counts.
- **ListCard**: overlapping poster fan (5), title, owner, count, likes.
- **ActivityRow**: actor avatar + sentence + poster thumb + relative time.
- **Histogram**: 10 bars (0.5–5), average, counts, a11y summary.
- **ShareCard**: 1080×1350 rendered by ImageRenderer; plum gradient, poster, stars, review excerpt, app wordmark text (no third-party marks).
- **SegmentBar**: top segmented control for Home / Activity / Profile tabs; accent underline.
- **PrimaryButton**: accent fill, `on-accent` text (6.7:1), disabled 50%.
States everywhere: loading (ProgressView), empty (EmptyState), error (ErrorBanner), signed-out (sign-in prompt).
