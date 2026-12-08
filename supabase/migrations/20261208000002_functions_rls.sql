-- Functions, triggers, RLS policies and storage for KDramaVerse.

-- ───────────────────────── Helpers ─────────────────────────
create or replace function public.contains_profanity(input text) returns boolean
language sql stable security definer set search_path = public as $$
  with norm as (
    select translate(lower(coalesce(input, '')), '0134@5$7!+', 'oieaasstit') as t
  )
  select exists (
    select 1 from public.banned_terms b, norm
    where
      -- whole word (Latin) or substring (Hangul)
      norm.t ~ ('(^|[^[:alpha:]])' || b.term || '($|[^[:alpha:]])')
      or (b.term ~ '[가-힣]' and position(b.term in norm.t) > 0)
      -- dotted / spaced-out spellings like f.u.c.k (5+ letter terms inside a word)
      or (char_length(b.term) >= 5 and position(b.term in regexp_replace(norm.t, '[^[:alpha:][:space:]]', '', 'g')) > 0)
  );
$$;

create or replace function public.has_accepted_terms(uid uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.terms_acceptances where user_id = uid and version >= 1)
     and not coalesce((select is_banned from public.profiles where id = uid), false);
$$;

create or replace function public.is_blocked_by_me(author uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select auth.uid() is not null and exists (
    select 1 from public.blocks where blocker_id = auth.uid() and blocked_id = author
  );
$$;

-- ───────────────────────── Triggers ─────────────────────────
create trigger guard_profile before update on public.profiles
  for each row execute function public.guard_profile_update();

create or replace function public.reject_profanity() returns trigger
language plpgsql as $$
declare txt text;
begin
  txt := case tg_table_name
    when 'threads' then new.title || ' ' || new.body
    when 'posts' then new.body
    when 'reviews' then new.body
    when 'custom_lists' then new.name
    else '' end;
  if public.contains_profanity(txt) then raise exception 'profanity' using errcode = 'P0001'; end if;
  return new;
end $$;
create trigger threads_profanity before insert or update on public.threads for each row execute function public.reject_profanity();
create trigger posts_profanity before insert or update on public.posts for each row execute function public.reject_profanity();
create trigger reviews_profanity before insert or update on public.reviews for each row execute function public.reject_profanity();
create trigger lists_profanity before insert or update on public.custom_lists for each row execute function public.reject_profanity();

create or replace function public.touch_updated_at() returns trigger language plpgsql as $$
begin new.updated_at := now(); return new; end $$;
create trigger reviews_touch before update on public.reviews for each row execute function public.touch_updated_at();
create trigger library_touch before update on public.library_items for each row execute function public.touch_updated_at();

-- Counters
create or replace function public.bump_reply_count() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if tg_op = 'INSERT' then update public.threads set reply_count = reply_count + 1 where id = new.thread_id;
  else update public.threads set reply_count = greatest(reply_count - 1, 0) where id = old.thread_id; end if;
  return null;
end $$;
create trigger posts_count after insert or delete on public.posts for each row execute function public.bump_reply_count();

create or replace function public.bump_like_count() returns trigger
language plpgsql security definer set search_path = public as $$
declare d integer := case when tg_op = 'INSERT' then 1 else -1 end;
        r public.likes := case when tg_op = 'INSERT' then new else old end;
begin
  if r.target_type = 'thread' then update public.threads set like_count = greatest(like_count + d, 0) where id = r.target_id;
  else update public.posts set like_count = greatest(like_count + d, 0) where id = r.target_id; end if;
  return null;
end $$;
create trigger likes_count after insert or delete on public.likes for each row execute function public.bump_like_count();

-- Reports feed the moderation queue; 3+ distinct reports auto-hide the item until a moderator reviews it.
create or replace function public.queue_report() returns trigger
language plpgsql security definer set search_path = public as $$
declare n integer;
begin
  insert into public.moderation_queue (target_type, target_id, report_count, reasons)
  values (new.target_type, new.target_id, 1, array[new.reason])
  on conflict (target_type, target_id) do update
    set report_count = moderation_queue.report_count + 1,
        reasons = array(select distinct unnest(moderation_queue.reasons || excluded.reasons)),
        last_reported_at = now(),
        status = case when moderation_queue.status = 'dismissed' then 'pending' else moderation_queue.status end
  returning report_count into n;
  if n >= 3 then
    if new.target_type = 'thread' then update public.threads set is_hidden = true where id = new.target_id;
    elsif new.target_type = 'post' then update public.posts set is_hidden = true where id = new.target_id;
    elsif new.target_type = 'review' then update public.reviews set is_hidden = true where id = new.target_id;
    end if;
    update public.moderation_queue set status = 'auto_hidden'
      where target_type = new.target_type and target_id = new.target_id and status = 'pending' and new.target_type <> 'user';
  end if;
  return new;
end $$;
create trigger reports_queue after insert on public.reports for each row execute function public.queue_report();

-- Badges (same rules as BadgeCatalog.earned in the app)
create or replace function public.award_badges(uid uuid) returns void
language plpgsql security definer set search_path = public as $$
declare
  n_reviews integer; n_eps integer; n_done integer; plus boolean; b text[] := '{}';
begin
  select count(*) into n_reviews from public.reviews where user_id = uid;
  select count(*) into n_eps from public.episode_progress where user_id = uid;
  select count(*) into n_done from public.library_items where user_id = uid and status = 'completed';
  select is_plus into plus from public.profiles where id = uid;
  if n_reviews >= 1 then b := b || 'first_review'; end if;
  if n_reviews >= 10 then b := b || 'critic'; end if;
  if n_eps >= 100 then b := b || 'marathoner'; end if;
  if n_done >= 10 then b := b || 'completionist'; end if;
  if plus then b := b || array['plus_member','golden_hanbok','moonlit_heart']; end if;
  update public.profiles set badges = b where id = uid and badges is distinct from b;
end $$;

create or replace function public.badges_trigger() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  perform public.award_badges(coalesce(new.user_id, old.user_id));
  return null;
end $$;
create trigger reviews_badges after insert or delete on public.reviews for each row execute function public.badges_trigger();
create trigger library_badges after insert or update of status on public.library_items for each row execute function public.badges_trigger();
create trigger progress_badges after insert on public.episode_progress for each row execute function public.badges_trigger();

-- ───────────────────────── RLS ─────────────────────────
alter table public.profiles enable row level security;
alter table public.subscriptions enable row level security;   -- no policies: service role only
alter table public.library_items enable row level security;
alter table public.custom_lists enable row level security;
alter table public.custom_list_items enable row level security;
alter table public.episode_progress enable row level security;
alter table public.reviews enable row level security;
alter table public.boards enable row level security;
alter table public.threads enable row level security;
alter table public.posts enable row level security;
alter table public.likes enable row level security;
alter table public.terms_acceptances enable row level security;
alter table public.blocks enable row level security;
alter table public.reports enable row level security;
alter table public.moderation_queue enable row level security;  -- no policies: moderators use the service role
alter table public.banned_terms enable row level security;      -- no policies
alter table public.device_tokens enable row level security;
alter table public.notified_episodes enable row level security; -- no policies

-- Profiles: public read (not banned), owner update.
create policy "profiles readable" on public.profiles for select using (not is_banned or id = auth.uid());
create policy "profiles self update" on public.profiles for update using (id = auth.uid()) with check (id = auth.uid());

-- Private per-user data.
create policy "library own" on public.library_items for all using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy "lists own" on public.custom_lists for all using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy "list items own" on public.custom_list_items for all
  using (exists (select 1 from public.custom_lists l where l.id = list_id and l.user_id = auth.uid()))
  with check (exists (select 1 from public.custom_lists l where l.id = list_id and l.user_id = auth.uid()));
create policy "progress own" on public.episode_progress for all using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy "devices own" on public.device_tokens for all using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy "terms own read" on public.terms_acceptances for select using (user_id = auth.uid());
create policy "terms own insert" on public.terms_acceptances for insert with check (user_id = auth.uid());
create policy "blocks own" on public.blocks for all using (blocker_id = auth.uid()) with check (blocker_id = auth.uid());
create policy "reports insert" on public.reports for insert with check (reporter_id = auth.uid());
create policy "reports own read" on public.reports for select using (reporter_id = auth.uid());

-- Reviews: public read (minus hidden/blocked), owner write.
create policy "reviews readable" on public.reviews for select
  using ((not is_hidden and not public.is_blocked_by_me(user_id)) or user_id = auth.uid());
create policy "reviews insert" on public.reviews for insert with check (user_id = auth.uid() and not coalesce((select is_banned from public.profiles where id = auth.uid()), false));
create policy "reviews update" on public.reviews for update using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy "reviews delete" on public.reviews for delete using (user_id = auth.uid());

-- Community: public read (minus hidden/blocked); posting requires accepted terms (EULA).
create policy "boards readable" on public.boards for select using (true);
create policy "threads readable" on public.threads for select
  using ((not is_hidden and not public.is_blocked_by_me(author_id)) or author_id = auth.uid());
create policy "threads insert" on public.threads for insert
  with check (author_id = auth.uid() and public.has_accepted_terms(auth.uid()));
create policy "threads update own" on public.threads for update using (author_id = auth.uid()) with check (author_id = auth.uid() and not is_hidden);
create policy "threads delete own" on public.threads for delete using (author_id = auth.uid());
create policy "posts readable" on public.posts for select
  using ((not is_hidden and not public.is_blocked_by_me(author_id)) or author_id = auth.uid());
create policy "posts insert" on public.posts for insert
  with check (author_id = auth.uid() and public.has_accepted_terms(auth.uid()));
create policy "posts delete own" on public.posts for delete using (author_id = auth.uid());
create policy "likes readable" on public.likes for select using (true);
create policy "likes own" on public.likes for insert with check (user_id = auth.uid());
create policy "likes delete own" on public.likes for delete using (user_id = auth.uid());

-- Users can't flip moderation flags on their own threads.
revoke update (is_hidden, like_count, reply_count) on public.threads from authenticated, anon;

-- ───────────────────────── Storage: avatars ─────────────────────────
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('avatars', 'avatars', true, 5242880, array['image/jpeg','image/png','image/gif'])
on conflict (id) do nothing;

create policy "avatars public read" on storage.objects for select using (bucket_id = 'avatars');
create policy "avatars own upload" on storage.objects for insert to authenticated with check (
  bucket_id = 'avatars'
  and (storage.foldername(name))[1] = auth.uid()::text
  and (lower(storage.extension(name)) <> 'gif'
       or exists (select 1 from public.profiles where id = auth.uid() and is_plus))   -- GIF avatars are Plus-only
);
create policy "avatars own update" on storage.objects for update to authenticated using (
  bucket_id = 'avatars' and (storage.foldername(name))[1] = auth.uid()::text);
create policy "avatars own delete" on storage.objects for delete to authenticated using (
  bucket_id = 'avatars' and (storage.foldername(name))[1] = auth.uid()::text);
