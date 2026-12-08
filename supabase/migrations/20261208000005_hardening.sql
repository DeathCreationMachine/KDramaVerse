-- Security advisor fixes.
-- 1) Pin search_path on the three non-definer trigger helpers.
alter function public.guard_counters() set search_path = public, pg_temp;
alter function public.reject_profanity() set search_path = public, pg_temp;
alter function public.touch_updated_at() set search_path = public, pg_temp;

-- 2) Trigger functions and award_badges are SECURITY DEFINER internals: they must not be callable as /rest/v1/rpc/*.
--    (Triggers fire regardless of EXECUTE grants.) Policy helpers and the three public RPCs
--    (rating_histogram, member_summary, friends_trending) stay executable on purpose.
revoke execute on function
  public.handle_new_user(),
  public.activity_from_comment(), public.activity_from_follow(), public.activity_from_like(),
  public.activity_from_list(), public.activity_from_log(), public.activity_from_rating(),
  public.badges_trigger(), public.bump_comment_count(), public.bump_like_count(), public.bump_reply_count(),
  public.cleanup_target(), public.queue_report(), public.award_badges(uuid)
from public, anon, authenticated;
