# Test plan
| ID | Flow | How | Auto |
|---|---|---|---|
| T01 | Launch release build, no crash | ci/smoke_launch.sh (SMOKE OK) | CI |
| T02 | Home → hero → drama detail, status menu, histogram | testOpenDramaAndSeeEpisodes | UI |
| T03 | Log a drama with a half-star rating, save | testLogDramaWithRating | UI |
| T04 | Follow/unfollow a member | testFollowToggleOnMemberProfile | UI |
| T05 | Free user: Stats + Year in Review locked | testFreeUserSeesLockedStatsAndYearInReview | UI |
| T06 | 13 screen scenarios render (home…paywall) | testCaptureScreenshots | UI |
| T07 | Diary grouping, logs, likes, comments, follows, activity | testDiaryLoggingAndSocial | unit |
| T08 | Ranked lists with notes, reorder | testListsRankedWithNotes | unit |
| T09 | RLS, counter guards, blocks, report auto-hide, RPCs | supabase/tests_social.sql | SQL |
| T10 | Contrast AA for all token pairs | design/contrast.py | script |
