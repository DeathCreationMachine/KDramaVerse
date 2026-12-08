-- KDramaVerse social diary: log entries (diary + reviews), per-drama ratings, follows, comments,
-- favorites (Top 4), richer lists, likes on logs/lists, and an activity feed filled by triggers.

-- ───────────────────────── Diary / reviews ─────────────────────────
create table public.log_entries (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  show_id integer not null,
  show_name text not null,
  poster_path text,
  season_number integer,
  episode_number integer,
  watched_on date not null default current_date,
  rating smallint check (rating between 1 and 10),          -- half-stars: 1 = ½★ … 10 = 5★
  liked boolean not null default false,
  rewatch boolean not null default false,
  review text not null default '' check (char_length(review) <= 10000),
  contains_spoilers boolean not null default false,
  tags text[] not null default '{}' check (cardinality(tags) <= 10),
  is_hidden boolean not null default false,
  like_count integer not null default 0,
  comment_count integer not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check ((season_number is null) = (episode_number is null)),
  check (watched_on <= current_date + 1)
);
create index log_entries_user_idx on public.log_entries (user_id, watched_on desc, created_at desc);
create index log_entries_show_idx on public.log_entries (show_id, like_count desc) where review <> '';
create index log_entries_recent_idx on public.log_entries (created_at desc) where review <> '';

-- Carry over v1 reviews as whole-series diary entries, then retire the table.
insert into public.log_entries (user_id, show_id, show_name, rating, review, contains_spoilers, is_hidden, watched_on, created_at)
select user_id, show_id, show_name, rating, body, contains_spoilers, is_hidden, created_at::date, created_at from public.reviews;
drop table public.reviews cascade;

-- A member's current rating / heart for a drama (one row per member per drama).
create table public.drama_ratings (
  user_id uuid not null references public.profiles(id) on delete cascade,
  show_id integer not null,
  show_name text not null,
  poster_path text,
  rating smallint check (rating between 1 and 10),
  liked boolean not null default false,
  updated_at timestamptz not null default now(),
  primary key (user_id, show_id)
);
create index drama_ratings_show_idx on public.drama_ratings (show_id);

-- ───────────────────────── Social graph ─────────────────────────
create table public.follows (
  follower_id uuid not null references public.profiles(id) on delete cascade,
  followee_id uuid not null references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (follower_id, followee_id),
  check (follower_id <> followee_id)
);
create index follows_followee_idx on public.follows (followee_id);

create table public.favorites (
  user_id uuid not null references public.profiles(id) on delete cascade,
  position smallint not null check (position between 1 and 4),
  show_id integer not null,
  show_name text not null,
  poster_path text,
  primary key (user_id, position),
  unique (user_id, show_id)
);

create table public.comments (
  id uuid primary key default gen_random_uuid(),
  target_type text not null check (target_type in ('log','list')),
  target_id uuid not null,
  author_id uuid not null references public.profiles(id) on delete cascade,
  body text not null check (char_length(body) between 1 and 2000),
  is_hidden boolean not null default false,
  created_at timestamptz not null default now()
);
create index comments_target_idx on public.comments (target_type, target_id, created_at);

-- ───────────────────────── Lists ─────────────────────────
alter table public.custom_lists drop constraint if exists custom_lists_name_check;
alter table public.custom_lists
  add constraint custom_lists_name_check check (char_length(name) between 1 and 60),
  add column description text not null default '' check (char_length(description) <= 2000),
  add column ranked boolean not null default false,
  add column is_public boolean not null default true,
  add column is_hidden boolean not null default false,
  add column like_count integer not null default 0,
  add column comment_count integer not null default 0,
  add column updated_at timestamptz not null default now();
alter table public.custom_list_items
  add column position integer not null default 0,
  add column note text not null default '' check (char_length(note) <= 1000);

-- ───────────────────────── Likes / reports targets ─────────────────────────
alter table public.likes drop constraint likes_target_type_check;
alter table public.likes add constraint likes_target_type_check check (target_type in ('thread','post','log','list'));
alter table public.reports drop constraint reports_target_type_check;
alter table public.reports add constraint reports_target_type_check check (target_type in ('thread','post','log','list','comment','user'));

-- ───────────────────────── Activity feed ─────────────────────────
create table public.activities (
  id uuid primary key default gen_random_uuid(),
  actor_id uuid not null references public.profiles(id) on delete cascade,
  kind text not null check (kind in ('logged','reviewed','liked_log','liked_list','created_list','followed','commented','liked_show')),
  subject_user_id uuid references public.profiles(id) on delete cascade,   -- whose thing it was (Incoming)
  show_id integer,
  show_name text,
  poster_path text,
  rating smallint,
  target_id uuid,
  target_title text,
  created_at timestamptz not null default now()
);
create index activities_actor_idx on public.activities (actor_id, created_at desc);
create index activities_subject_idx on public.activities (subject_user_id, created_at desc);
create index activities_target_idx on public.activities (target_id);

-- ───────────────────────── Functions & triggers ─────────────────────────
-- Profanity check now also covers review text, list descriptions, entry notes and tags.
create or replace function public.reject_profanity() returns trigger
language plpgsql as $$
declare r jsonb := to_jsonb(new); txt text;
begin
  txt := concat_ws(' ', r->>'title', r->>'body', r->>'name', r->>'review', r->>'description', r->>'note',
                   case when r ? 'tags' then (select string_agg(value, ' ') from jsonb_array_elements_text(r->'tags')) end);
  if public.contains_profanity(txt) then raise exception 'profanity' using errcode = 'P0001'; end if;
  return new;
end $$;
create trigger logs_profanity before insert or update on public.log_entries for each row execute function public.reject_profanity();
create trigger comments_profanity before insert or update on public.comments for each row execute function public.reject_profanity();
create trigger list_items_profanity before insert or update on public.custom_list_items for each row execute function public.reject_profanity();
create trigger logs_touch before update on public.log_entries for each row execute function public.touch_updated_at();
create trigger lists_touch before update on public.custom_lists for each row execute function public.touch_updated_at();
create trigger ratings_touch before update on public.drama_ratings for each row execute function public.touch_updated_at();

create or replace function public.bump_like_count() returns trigger
language plpgsql security definer set search_path = public as $$
declare d integer := case when tg_op = 'INSERT' then 1 else -1 end;
        r public.likes := case when tg_op = 'INSERT' then new else old end;
begin
  if r.target_type = 'thread' then update public.threads set like_count = greatest(like_count + d, 0) where id = r.target_id;
  elsif r.target_type = 'post' then update public.posts set like_count = greatest(like_count + d, 0) where id = r.target_id;
  elsif r.target_type = 'log' then update public.log_entries set like_count = greatest(like_count + d, 0) where id = r.target_id;
  elsif r.target_type = 'list' then update public.custom_lists set like_count = greatest(like_count + d, 0) where id = r.target_id;
  end if;
  return null;
end $$;

create or replace function public.bump_comment_count() returns trigger
language plpgsql security definer set search_path = public as $$
declare d integer := case when tg_op = 'INSERT' then 1 else -1 end;
        r public.comments := case when tg_op = 'INSERT' then new else old end;
begin
  if r.target_type = 'log' then update public.log_entries set comment_count = greatest(comment_count + d, 0) where id = r.target_id;
  else update public.custom_lists set comment_count = greatest(comment_count + d, 0) where id = r.target_id; end if;
  return null;
end $$;
create trigger comments_count after insert or delete on public.comments for each row execute function public.bump_comment_count();

-- True when either user has blocked the other (security definer: blocks rows are private to the blocker).
create or replace function public.blocked_between(x uuid, y uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.blocks where (blocker_id = x and blocked_id = y) or (blocker_id = y and blocked_id = x));
$$;

-- Clients can't write moderation flags or counters (table-level grants would otherwise allow it).
create or replace function public.guard_counters() returns trigger
language plpgsql as $$
declare o jsonb := to_jsonb(old); n jsonb := to_jsonb(new); k text;
begin
  if current_user in ('authenticated', 'anon') then
    foreach k in array array['is_hidden','like_count','comment_count','reply_count'] loop
      if o ? k and (o->k) is distinct from (n->k) then raise exception 'cannot modify %', k using errcode = '42501'; end if;
    end loop;
  end if;
  return new;
end $$;
create trigger logs_guard before update on public.log_entries for each row execute function public.guard_counters();
create trigger lists_guard before update on public.custom_lists for each row execute function public.guard_counters();
create trigger threads_guard before update on public.threads for each row execute function public.guard_counters();

-- Can the current user see this log / list? (used by comment + like policies)
create or replace function public.can_see_target(t text, tid uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select case t
    when 'log' then exists (select 1 from public.log_entries l where l.id = tid
                            and ((not l.is_hidden and not public.is_blocked_by_me(l.user_id)) or l.user_id = auth.uid()))
    when 'list' then exists (select 1 from public.custom_lists l where l.id = tid
                             and ((l.is_public and not l.is_hidden and not public.is_blocked_by_me(l.user_id)) or l.user_id = auth.uid()))
    when 'thread' then exists (select 1 from public.threads x where x.id = tid)
    when 'post' then exists (select 1 from public.posts x where x.id = tid)
    else false end;
$$;

create or replace function public.target_owner(t text, tid uuid) returns uuid
language sql stable security definer set search_path = public as $$
  select case t
    when 'log' then (select user_id from public.log_entries where id = tid)
    when 'list' then (select user_id from public.custom_lists where id = tid)
  end;
$$;

-- Activity writers (security definer: clients can't insert activities directly).
create or replace function public.activity_from_log() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if tg_op = 'DELETE' then delete from public.activities where target_id = old.id; return null; end if;
  insert into public.activities (actor_id, kind, show_id, show_name, poster_path, rating, target_id, target_title)
  values (new.user_id, case when new.review <> '' then 'reviewed' else 'logged' end, new.show_id, new.show_name, new.poster_path,
          new.rating, new.id, case when new.episode_number is not null then 'S' || new.season_number || ' · E' || new.episode_number end);
  return null;
end $$;
create trigger logs_activity after insert or delete on public.log_entries for each row execute function public.activity_from_log();

create or replace function public.activity_from_like() returns trigger
language plpgsql security definer set search_path = public as $$
declare owner uuid; title text; sid integer; sname text; poster text;
begin
  if new.target_type = 'log' then
    select user_id, show_name, show_id, show_name, poster_path into owner, title, sid, sname, poster from public.log_entries where id = new.target_id;
  elsif new.target_type = 'list' then
    select user_id, name into owner, title from public.custom_lists where id = new.target_id;
  else return null; end if;
  insert into public.activities (actor_id, kind, subject_user_id, show_id, show_name, poster_path, target_id, target_title)
  values (new.user_id, 'liked_' || new.target_type, owner, sid, sname, poster, new.target_id, title);
  return null;
end $$;
create trigger likes_activity after insert on public.likes for each row execute function public.activity_from_like();

create or replace function public.activity_from_follow() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into public.activities (actor_id, kind, subject_user_id) values (new.follower_id, 'followed', new.followee_id);
  perform public.award_badges(new.followee_id);
  return null;
end $$;
create trigger follows_activity after insert on public.follows for each row execute function public.activity_from_follow();

create or replace function public.activity_from_comment() returns trigger
language plpgsql security definer set search_path = public as $$
declare title text;
begin
  title := case new.target_type when 'log' then (select show_name from public.log_entries where id = new.target_id)
                                else (select name from public.custom_lists where id = new.target_id) end;
  insert into public.activities (actor_id, kind, subject_user_id, target_id, target_title)
  values (new.author_id, 'commented', public.target_owner(new.target_type, new.target_id), new.target_id, title);
  return null;
end $$;
create trigger comments_activity after insert on public.comments for each row execute function public.activity_from_comment();

create or replace function public.activity_from_list() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.is_public then
    insert into public.activities (actor_id, kind, target_id, target_title) values (new.user_id, 'created_list', new.id, new.name);
  end if;
  return null;
end $$;
create trigger lists_activity after insert on public.custom_lists for each row execute function public.activity_from_list();

create or replace function public.activity_from_rating() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.liked and (tg_op = 'INSERT' or not old.liked) then
    insert into public.activities (actor_id, kind, show_id, show_name, poster_path)
    values (new.user_id, 'liked_show', new.show_id, new.show_name, new.poster_path);
  end if;
  return null;
end $$;
create trigger ratings_activity after insert or update of liked on public.drama_ratings for each row execute function public.activity_from_rating();

-- Clean up likes/comments/activities that point at deleted logs or lists (no FK because targets are polymorphic).
create or replace function public.cleanup_target() returns trigger
language plpgsql security definer set search_path = public as $$
declare t text := case tg_table_name when 'log_entries' then 'log' else 'list' end;
begin
  delete from public.likes where target_type = t and target_id = old.id;
  delete from public.comments where target_type = t and target_id = old.id;
  delete from public.activities where target_id = old.id;
  return null;
end $$;
create trigger logs_cleanup after delete on public.log_entries for each row execute function public.cleanup_target();
create trigger lists_cleanup after delete on public.custom_lists for each row execute function public.cleanup_target();

-- Moderation: 3+ reports auto-hide logs, lists and comments too.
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
    elsif new.target_type = 'log' then update public.log_entries set is_hidden = true where id = new.target_id;
    elsif new.target_type = 'list' then update public.custom_lists set is_hidden = true where id = new.target_id;
    elsif new.target_type = 'comment' then update public.comments set is_hidden = true where id = new.target_id;
    end if;
    update public.moderation_queue set status = 'auto_hidden'
      where target_type = new.target_type and target_id = new.target_id and status = 'pending' and new.target_type <> 'user';
  end if;
  return new;
end $$;

-- Badges (same rules as BadgeCatalog.earned in the app)
create or replace function public.award_badges(uid uuid) returns void
language plpgsql security definer set search_path = public as $$
declare
  n_logs integer; n_reviews integer; n_eps integer; n_done integer; n_followers integer; n_lists integer; plus boolean; b text[] := '{}';
begin
  select count(*), count(*) filter (where review <> '') into n_logs, n_reviews from public.log_entries where user_id = uid;
  select count(*) into n_eps from public.episode_progress where user_id = uid;
  select count(*) into n_done from public.library_items where user_id = uid and status = 'completed';
  select count(*) into n_followers from public.follows where followee_id = uid;
  select count(*) into n_lists from public.custom_lists where user_id = uid and is_public;
  select is_plus into plus from public.profiles where id = uid;
  if n_logs >= 1 then b := array_append(b, 'first_log'); end if;
  if n_reviews >= 1 then b := array_append(b, 'first_review'); end if;
  if n_reviews >= 10 then b := array_append(b, 'critic'); end if;
  if n_eps >= 100 then b := array_append(b, 'marathoner'); end if;
  if n_done >= 10 then b := array_append(b, 'completionist'); end if;
  if n_followers >= 10 then b := array_append(b, 'social_butterfly'); end if;
  if n_lists >= 3 then b := array_append(b, 'curator'); end if;
  if plus then b := b || array['plus_member','golden_hanbok','moonlit_heart']; end if;
  update public.profiles set badges = b where id = uid and badges is distinct from b;
end $$;
create trigger logs_badges after insert or delete or update of review on public.log_entries for each row execute function public.badges_trigger();
create trigger lists_badges after insert or delete or update of is_public on public.custom_lists for each row execute function public.badges_trigger();

-- ───────────────────────── RPCs ─────────────────────────
-- Ratings histogram for a drama: counts[1..10] (½★..5★), hearts, members who watched.
create or replace function public.rating_histogram(p_show integer) returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'counts', (select jsonb_agg(coalesce(c.n, 0) order by g.r)
               from generate_series(1, 10) g(r)
               left join (select rating, count(*) n from public.drama_ratings where show_id = p_show and rating is not null group by rating) c
                 on c.rating = g.r),
    'likes', (select count(*) from public.drama_ratings where show_id = p_show and liked),
    'watched', (select count(distinct u) from (select user_id u from public.log_entries where show_id = p_show
                                               union select user_id from public.drama_ratings where show_id = p_show) x)
  );
$$;

create or replace function public.member_summary(p_user uuid) returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'followers', (select count(*) from public.follows where followee_id = p_user),
    'following', (select count(*) from public.follows where follower_id = p_user),
    'is_following', exists (select 1 from public.follows where follower_id = auth.uid() and followee_id = p_user),
    'dramas_watched', (select count(distinct s) from (select show_id s from public.log_entries where user_id = p_user
                         union select show_id from public.library_items where user_id = p_user and status = 'completed') x),
    'this_year', (select count(distinct show_id) from public.log_entries
                  where user_id = p_user and extract(year from watched_on) = extract(year from current_date)),
    'list_count', (select count(*) from public.custom_lists where user_id = p_user and (is_public or user_id = auth.uid()))
  );
$$;

-- Dramas most logged by the people I follow in the last 60 days.
create or replace function public.friends_trending() returns table (show_id integer, show_name text, poster_path text, friends bigint)
language sql stable security invoker set search_path = public as $$
  select l.show_id, max(l.show_name), max(l.poster_path), count(distinct l.user_id)
  from public.log_entries l
  join public.follows f on f.followee_id = l.user_id and f.follower_id = auth.uid()
  where l.watched_on >= current_date - 60
  group by l.show_id
  order by 4 desc, 2
  limit 20;
$$;

-- ───────────────────────── RLS ─────────────────────────
alter table public.log_entries enable row level security;
alter table public.drama_ratings enable row level security;
alter table public.follows enable row level security;
alter table public.favorites enable row level security;
alter table public.comments enable row level security;
alter table public.activities enable row level security;

create policy "logs readable" on public.log_entries for select
  using ((not is_hidden and not public.is_blocked_by_me(user_id)) or user_id = auth.uid());
create policy "logs insert own" on public.log_entries for insert
  with check (user_id = auth.uid() and not coalesce((select is_banned from public.profiles where id = auth.uid()), false)
              and (review = '' or public.has_accepted_terms(auth.uid())));
create policy "logs update own" on public.log_entries for update using (user_id = auth.uid())
  with check (user_id = auth.uid() and (review = '' or public.has_accepted_terms(auth.uid())));
create policy "logs delete own" on public.log_entries for delete using (user_id = auth.uid());
revoke update (is_hidden, like_count, comment_count) on public.log_entries from authenticated, anon;

create policy "ratings readable" on public.drama_ratings for select using (not public.is_blocked_by_me(user_id));
create policy "ratings own" on public.drama_ratings for all using (user_id = auth.uid()) with check (user_id = auth.uid());

create policy "follows readable" on public.follows for select using (true);
create policy "follows insert own" on public.follows for insert
  with check (follower_id = auth.uid() and not public.blocked_between(auth.uid(), followee_id));
create policy "follows delete own" on public.follows for delete using (follower_id = auth.uid() or followee_id = auth.uid());

create policy "favorites readable" on public.favorites for select using (true);
create policy "favorites own" on public.favorites for all using (user_id = auth.uid()) with check (user_id = auth.uid());

create policy "comments readable" on public.comments for select
  using (((not is_hidden and not public.is_blocked_by_me(author_id)) or author_id = auth.uid()) and public.can_see_target(target_type, target_id));
create policy "comments insert" on public.comments for insert
  with check (author_id = auth.uid() and public.has_accepted_terms(auth.uid()) and public.can_see_target(target_type, target_id)
              and not public.blocked_between(auth.uid(), public.target_owner(target_type, target_id)));
-- Authors can delete their comments; owners can remove comments on their own review/list.
create policy "comments delete" on public.comments for delete
  using (author_id = auth.uid() or public.target_owner(target_type, target_id) = auth.uid());
revoke update on public.comments from authenticated, anon;

create policy "activities visible" on public.activities for select
  using (not public.is_blocked_by_me(actor_id) and (
    actor_id = auth.uid() or subject_user_id = auth.uid()
    or exists (select 1 from public.follows f where f.follower_id = auth.uid() and f.followee_id = actor_id)));
-- no insert/update/delete policies: triggers only

-- Lists: public lists are readable by everyone; private ones only by the owner.
drop policy "lists own" on public.custom_lists;
drop policy "list items own" on public.custom_list_items;
create policy "lists readable" on public.custom_lists for select
  using (user_id = auth.uid() or (is_public and not is_hidden and not public.is_blocked_by_me(user_id)));
create policy "lists insert own" on public.custom_lists for insert with check (user_id = auth.uid());
create policy "lists update own" on public.custom_lists for update using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy "lists delete own" on public.custom_lists for delete using (user_id = auth.uid());
revoke update (is_hidden, like_count, comment_count) on public.custom_lists from authenticated, anon;
create policy "list items readable" on public.custom_list_items for select using (public.can_see_target('list', list_id));
create policy "list items own" on public.custom_list_items for all
  using (exists (select 1 from public.custom_lists l where l.id = list_id and l.user_id = auth.uid()))
  with check (exists (select 1 from public.custom_lists l where l.id = list_id and l.user_id = auth.uid()));

-- Watchlists are public (plan-to-watch only); the rest of the library stays private.
create policy "watchlist public" on public.library_items for select
  using (status = 'plan_to_watch' and not public.is_blocked_by_me(user_id));

-- Likes on logs/lists require that the target is visible.
drop policy "likes own" on public.likes;
create policy "likes own" on public.likes for insert with check (user_id = auth.uid() and public.can_see_target(target_type, target_id));

grant execute on function public.rating_histogram(integer), public.member_summary(uuid), public.friends_trending() to anon, authenticated;
