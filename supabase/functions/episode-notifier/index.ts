// Runs hourly (pg_cron, see migrations/20261208000003_episode_cron.sql; it sends the Vault 'cron_secret').
// For every show on someone's Watching list, asks TVmaze (no API key) for the most recent aired episode;
// if it aired in the last 36 hours and we haven't announced it yet, sends an APNs alert to each watcher
// who has alerts on. show_id is the TVmaze show id.
// TVmaze allows ~20 calls / 10 s per IP, so calls are spaced 600 ms apart and the loop stops at a time budget;
// the starting show rotates every hour so every show is reached within the 36 h window even with many shows.
import { sendPush } from "../_shared/apns.ts";
import { admin, env, json } from "../_shared/util.ts";

type Ep = { season: number; number: number | null; airstamp: string | null; name?: string };
type TVShow = { name: string; _embedded?: { previousepisode?: Ep | null } };

const sleep = (ms: number) => new Promise((r) => setTimeout(r, ms));

async function tvmazeShow(id: number): Promise<TVShow | null> {
  for (let attempt = 0; attempt < 3; attempt++) {
    const res = await fetch(`https://api.tvmaze.com/shows/${id}?embed=previousepisode`, { headers: { Accept: "application/json" } });
    if (res.ok) return await res.json();
    if (res.status === 429 || res.status >= 500) { await sleep(2000 * (attempt + 1)); continue; }
    return null; // 404 etc.
  }
  return null;
}

Deno.serve(async (req) => {
  const db = admin();
  // Callers: pg_cron (shared secret from Vault, see migration 3) or anyone holding the service-role key.
  const bearer = (req.headers.get("Authorization") ?? "").replace(/^Bearer /, "");
  let allowed = bearer.length > 0 && bearer === env("SUPABASE_SERVICE_ROLE_KEY");
  if (!allowed && bearer) {
    const { data: secret } = await db.rpc("get_cron_secret");
    allowed = typeof secret === "string" && secret.length > 0 && secret === bearer;
  }
  if (!allowed) return json({ error: "forbidden" }, 403);

  const { data: watching, error } = await db.from("library_items").select("show_id,user_id,show_name").eq("status", "watching").limit(50000);
  if (error) return json({ error: error.message }, 500);
  const byShow = new Map<number, string[]>();
  for (const row of watching ?? []) byShow.set(row.show_id, [...(byShow.get(row.show_id) ?? []), row.user_id]);

  const entries = [...byShow.entries()];
  const offset = entries.length ? Math.floor(Date.now() / 3_600_000) % entries.length : 0;
  const ordered = [...entries.slice(offset), ...entries.slice(0, offset)];
  const deadline = Date.now() + 110_000;

  const now = Date.now();
  let sent = 0, announced = 0, pruned = 0;
  let checked = 0;
  for (const [showId, users] of ordered) {
    if (Date.now() > deadline) break;
    if (checked++ > 0) await sleep(600);
    const show = await tvmazeShow(showId);
    const ep = show?._embedded?.previousepisode;
    if (!show || !ep?.airstamp || ep.number == null) continue; // specials have no number
    const aired = Date.parse(ep.airstamp);
    if (!(aired <= now && now - aired < 36 * 3600 * 1000)) continue;

    // Claim the episode first so concurrent runs never double-send.
    const { error: claimErr } = await db.from("notified_episodes")
      .insert({ show_id: showId, season_number: ep.season, episode_number: ep.number });
    if (claimErr) continue; // already announced
    announced++;

    const { data: recipients } = await db.from("profiles").select("id").in("id", users).eq("notify_new_episodes", true);
    const ids = (recipients ?? []).map((r) => r.id);
    if (!ids.length) continue;
    const { data: tokens } = await db.from("device_tokens").select("token,sandbox").in("user_id", ids);
    for (const t of tokens ?? []) {
      const r = await sendPush(t.token, t.sandbox, {
        aps: { alert: { title: show.name, body: `Episode ${ep.number} is out now. Mark it watched in KDramaVerse.` }, sound: "default" },
        show_id: showId,
      });
      if (r.ok) sent++;
      else if (r.status === 410 || r.reason === "BadDeviceToken" || r.reason === "Unregistered") {
        await db.from("device_tokens").delete().eq("token", t.token);
        pruned++;
      }
    }
  }
  return json({ shows: byShow.size, checked, announced, sent, pruned });
});
