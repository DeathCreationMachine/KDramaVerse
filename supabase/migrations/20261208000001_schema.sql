-- KDramaVerse schema. Metadata only: no video is ever stored or streamed.
create extension if not exists pgcrypto;

-- ───────────────────────── Profiles ─────────────────────────
create table public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  username text not null unique check (username ~ '^[A-Za-z0-9_.]{3,20}$'),
  bio text not null default '' check (char_length(bio) <= 160),
  avatar_url text,
  avatar_is_gif boolean not null default false,
  aura text not null default 'none' check (aura in ('none','petals','moonlight','neonHeart','starfall')),
  name_color text not null default 'standard' check (name_color in ('standard','rose','gold','lavender','mint','sky','coral','aurora')),
  is_plus boolean not null default false,          -- server-managed (sync-plus function)
  plus_expires_at timestamptz,
  badges text[] not null default '{}',            -- server-managed (award_badges)
  notify_new_episodes boolean not null default true,
  is_banned boolean not null default false,       -- moderation
  created_at timestamptz not null default now()
);

-- Auto-create a profile for every new auth user.
create or replace function public.handle_new_user() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into public.profiles (id, username)
  values (new.id, 'user_' || substr(replace(new.id::text, '-', ''), 1, 10));
  return new;
end $$;
create trigger on_auth_user_created after insert on auth.users
  for each row execute function public.handle_new_user();

-- Users can't grant themselves Plus, badges or unban themselves; Plus-only perks are reset for free users.
create or replace function public.guard_profile_update() returns trigger
language plpgsql set search_path = public as $$   -- NOT security definer: current_user must be the caller's role
begin
  -- Direct client updates run as 'authenticated'; the service role and SECURITY DEFINER helpers (award_badges) may change these.
  if current_user in ('authenticated', 'anon') then
    new.is_plus := old.is_plus;
    new.plus_expires_at := old.plus_expires_at;
    new.badges := old.badges;
    new.is_banned := old.is_banned;
    new.created_at := old.created_at;
  end if;
  if not new.is_plus then
    if new.name_color <> 'standard' and new.name_color is distinct from old.name_color then raise exception 'plus_required'; end if;
    if new.aura <> 'none' and new.aura is distinct from old.aura then raise exception 'plus_required'; end if;
    if new.avatar_is_gif and not old.avatar_is_gif then raise exception 'plus_required'; end if;
  end if;
  if public.contains_profanity(new.username || ' ' || new.bio) then raise exception 'profanity'; end if;
  return new;
end $$;

-- Private App Store subscription state (service role only; written by the sync-plus function).
create table public.subscriptions (
  user_id uuid primary key references public.profiles(id) on delete cascade,
  original_transaction_id text not null unique,
  product_id text,
  status integer,              -- App Store Server API status: 1 active, 2 expired, 3 billing retry, 4 grace, 5 revoked
  expires_at timestamptz,
  environment text,
  updated_at timestamptz not null default now()
);

-- ───────────────────────── Library ─────────────────────────
create table public.library_items (
  user_id uuid not null references public.profiles(id) on delete cascade,
  show_id integer not null,
  status text not null check (status in ('watching','plan_to_watch','completed','dropped')),
  show_name text not null,
  poster_path text,
  genres text[] not null default '{}',
  total_episodes integer not null default 0,
  runtime_minutes integer not null default 60,
  year text,
  updated_at timestamptz not null default now(),
  primary key (user_id, show_id)
);
create index library_watching_idx on public.library_items (show_id) where status = 'watching';

create table public.custom_lists (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  name text not null check (char_length(name) between 1 and 40),
  emoji text,
  created_at timestamptz not null default now()
);
create table public.custom_list_items (
  list_id uuid not null references public.custom_lists(id) on delete cascade,
  show_id integer not null,
  show_name text not null,
  poster_path text,
  genres text[] not null default '{}',
  total_episodes integer not null default 0,
  runtime_minutes integer not null default 60,
  year text,
  added_at timestamptz not null default now(),
  primary key (list_id, show_id)
);

create table public.episode_progress (
  user_id uuid not null references public.profiles(id) on delete cascade,
  show_id integer not null,
  season_number integer not null,
  episode_number integer not null,
  runtime_minutes integer not null default 60,
  watched_at timestamptz not null default now(),
  primary key (user_id, show_id, season_number, episode_number)
);

-- ───────────────────────── Reviews ─────────────────────────
create table public.reviews (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  show_id integer not null,
  show_name text not null,
  rating smallint not null check (rating between 1 and 10),
  body text not null default '' check (char_length(body) <= 5000),
  contains_spoilers boolean not null default false,
  is_hidden boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (user_id, show_id)
);
create index reviews_show_idx on public.reviews (show_id, created_at desc);

-- ───────────────────────── Community ─────────────────────────
create table public.boards (
  id text primary key,
  title text not null,
  subtitle text not null default '',
  symbol text not null default 'bubble.left',
  sort integer not null default 0
);
insert into public.boards (id, title, subtitle, symbol, sort) values
  ('general', 'General Chat', 'Anything K-drama', 'bubble.left.and.bubble.right.fill', 1),
  ('recommendations', 'Recommendations', 'What should I watch next?', 'sparkles.tv.fill', 2),
  ('ost', 'OST & Music', 'Soundtracks on repeat', 'music.note', 3),
  ('news', 'Casting & News', 'Upcoming dramas and casting talk', 'newspaper.fill', 4),
  ('drama', 'Drama Threads', 'Episode discussions for each show', 'film.stack.fill', 5);

create table public.threads (
  id uuid primary key default gen_random_uuid(),
  board_id text not null references public.boards(id),
  show_id integer,
  show_name text,
  author_id uuid not null references public.profiles(id) on delete cascade,
  title text not null check (char_length(title) between 3 and 120),
  body text not null check (char_length(body) between 1 and 5000),
  reply_count integer not null default 0,
  like_count integer not null default 0,
  is_hidden boolean not null default false,
  created_at timestamptz not null default now()
);
create index threads_board_idx on public.threads (board_id, created_at desc);
create index threads_show_idx on public.threads (show_id, created_at desc);

create table public.posts (
  id uuid primary key default gen_random_uuid(),
  thread_id uuid not null references public.threads(id) on delete cascade,
  author_id uuid not null references public.profiles(id) on delete cascade,
  parent_post_id uuid references public.posts(id) on delete set null,
  body text not null check (char_length(body) between 1 and 5000),
  like_count integer not null default 0,
  is_hidden boolean not null default false,
  created_at timestamptz not null default now()
);
create index posts_thread_idx on public.posts (thread_id, created_at);

create table public.likes (
  user_id uuid not null references public.profiles(id) on delete cascade,
  target_type text not null check (target_type in ('thread','post')),
  target_id uuid not null,
  created_at timestamptz not null default now(),
  primary key (user_id, target_type, target_id)
);

-- ───────────────────────── Safety (Guideline 1.2) ─────────────────────────
create table public.terms_acceptances (
  user_id uuid not null references public.profiles(id) on delete cascade,
  version integer not null,
  accepted_at timestamptz not null default now(),
  primary key (user_id, version)
);

create table public.blocks (
  blocker_id uuid not null references public.profiles(id) on delete cascade,
  blocked_id uuid not null references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (blocker_id, blocked_id),
  check (blocker_id <> blocked_id)
);

create table public.reports (
  id uuid primary key default gen_random_uuid(),
  reporter_id uuid references public.profiles(id) on delete set null,
  target_type text not null check (target_type in ('thread','post','review','user')),
  target_id uuid not null,
  reason text not null check (reason in ('spam','harassment','hate','sexual','spoilers','other')),
  note text check (char_length(note) <= 1000),
  created_at timestamptz not null default now(),
  unique (reporter_id, target_type, target_id)
);

-- One row per reported item. Moderators work this queue (Supabase dashboard / service role).
create table public.moderation_queue (
  id uuid primary key default gen_random_uuid(),
  target_type text not null,
  target_id uuid not null,
  report_count integer not null default 0,
  reasons text[] not null default '{}',
  status text not null default 'pending' check (status in ('pending','auto_hidden','removed','dismissed','user_banned')),
  first_reported_at timestamptz not null default now(),
  last_reported_at timestamptz not null default now(),
  reviewed_at timestamptz,
  moderator_note text,
  unique (target_type, target_id)
);

create table public.banned_terms (term text primary key);
insert into public.banned_terms (term) values
  ('fuck'),('fucker'),('fucking'),('motherfucker'),('shit'),('bullshit'),('bitch'),('bastard'),('asshole'),('dick'),('cunt'),
  ('pussy'),('whore'),('slut'),('faggot'),('fag'),('retard'),('nigger'),('nigga'),('chink'),('spic'),('kike'),('twat'),
  ('wanker'),('cocksucker'),('dickhead'),('porn'),('씨발'),('시발'),('개새끼'),('병신'),('좆'),('지랄'),('썅'),('미친놈'),('니미');

-- ───────────────────────── Push ─────────────────────────
create table public.device_tokens (
  token text primary key,
  user_id uuid not null references public.profiles(id) on delete cascade,
  sandbox boolean not null default false,
  platform text not null default 'ios',
  updated_at timestamptz not null default now()
);
create table public.notified_episodes (
  show_id integer not null,
  season_number integer not null,
  episode_number integer not null,
  notified_at timestamptz not null default now(),
  primary key (show_id, season_number, episode_number)
);
