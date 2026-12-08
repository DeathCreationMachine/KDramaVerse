-- Hourly job that calls the episode-notifier Edge Function.
-- The job authenticates with a random shared secret kept in Vault (name 'cron_secret'), so the service-role key
-- never has to be copied into the database. Before the job can run, create two Vault secrets once per project:
--   select vault.create_secret('https://<project-ref>.supabase.co', 'project_url');
--   select vault.create_secret(encode(gen_random_bytes(32), 'hex'), 'cron_secret');
create extension if not exists pg_cron;
create extension if not exists pg_net;

-- Lets the Edge Function (service role only) read the shared secret to check incoming cron calls.
create or replace function public.get_cron_secret() returns text
language sql security definer set search_path = '' as $$
  select decrypted_secret from vault.decrypted_secrets where name = 'cron_secret' limit 1
$$;
revoke all on function public.get_cron_secret() from public, anon, authenticated;
grant execute on function public.get_cron_secret() to service_role;

select cron.schedule(
  'kdramaverse-episode-notifier',
  '15 * * * *',
  $$
  select net.http_post(
    url := (select decrypted_secret from vault.decrypted_secrets where name = 'project_url') || '/functions/v1/episode-notifier',
    headers := jsonb_build_object(
      'Content-Type', 'application/json',
      'Authorization', 'Bearer ' || (select decrypted_secret from vault.decrypted_secrets where name = 'cron_secret')
    ),
    body := '{}'::jsonb,
    timeout_milliseconds := 120000
  );
  $$
);
