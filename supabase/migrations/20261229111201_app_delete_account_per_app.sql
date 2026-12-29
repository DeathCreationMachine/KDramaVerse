-- Per-app account deletion for the shared auth.users of Send Him Missions (schema shm)
-- and KDramaVerse (schema public). Called only by the delete Edge Functions (service role).
-- Returns true when the caller should delete the auth user (person has no account left in the other app).

create or replace function public.kdv_has_data(p_uid uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  -- Meaningful KDramaVerse usage. The auto-created public.profiles row does NOT count.
  select exists (select 1 from public.library_items     where user_id     = p_uid)
      or exists (select 1 from public.episode_progress  where user_id     = p_uid)
      or exists (select 1 from public.subscriptions     where user_id     = p_uid)
      or exists (select 1 from public.custom_lists      where user_id     = p_uid)
      or exists (select 1 from public.favorites         where user_id     = p_uid)
      or exists (select 1 from public.log_entries       where user_id     = p_uid)
      or exists (select 1 from public.drama_ratings     where user_id     = p_uid)
      or exists (select 1 from public.threads           where author_id   = p_uid)
      or exists (select 1 from public.posts             where author_id   = p_uid)
      or exists (select 1 from public.comments          where author_id   = p_uid)
      or exists (select 1 from public.likes             where user_id     = p_uid)
      or exists (select 1 from public.follows           where follower_id = p_uid)
      or exists (select 1 from public.blocks            where blocker_id  = p_uid)
      or exists (select 1 from public.terms_acceptances where user_id     = p_uid)
      or exists (select 1 from public.device_tokens     where user_id     = p_uid);
$$;

create or replace function public.app_delete_account(p_uid uuid, p_app text, p_session uuid default null)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  keep_auth boolean;
begin
  if p_uid is null then raise exception 'uid required'; end if;

  if p_app = 'shm' then
    -- Same steps the shm-delete-account function always did.
    update shm.profiles set partner_id = null where partner_id = p_uid;
    delete from shm.profiles where id = p_uid;            -- cascades missions, rewards, tokens, ...
    keep_auth := public.kdv_has_data(p_uid);
    if keep_auth then
      -- Rows that would otherwise only go away with the auth user.
      delete from shm.app_usage           where user_id = p_uid;
      delete from shm.feedback            where user_id = p_uid;
      delete from shm.member_messages     where user_id = p_uid;
      delete from shm_launch.first_members where user_id = p_uid;
    end if;

  elsif p_app = 'kdv' then
    keep_auth := exists (select 1 from shm.profiles where id = p_uid);
    if keep_auth then
      -- Remove every KDramaVerse row (all cascade from public.profiles), then put back the
      -- blank profile the signup trigger gives every account.
      delete from public.profiles where id = p_uid;
      insert into public.profiles (id, username)
      values (p_uid, 'user_' || substr(replace(p_uid::text, '-', ''), 1, 10));
    end if;

  else
    raise exception 'unknown app %', p_app;
  end if;

  -- Person keeps the other app: end only the session that asked for the deletion.
  if keep_auth and p_session is not null then
    delete from auth.sessions where id = p_session and user_id = p_uid;
  end if;

  return not keep_auth;
end
$$;

revoke all on function public.kdv_has_data(uuid) from public, anon, authenticated;
revoke all on function public.app_delete_account(uuid, text, uuid) from public, anon, authenticated;
grant execute on function public.kdv_has_data(uuid) to service_role;
grant execute on function public.app_delete_account(uuid, text, uuid) to service_role;
