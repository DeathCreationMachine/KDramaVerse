// Runs hourly (pg_cron, see migrations/20261208000003_episode_cron.sql).
// For every show on someone's Watching list, asks TMDB for the latest aired episode; if it aired in the
// last 36 hours and we haven't announced it yet, sends an APNs alert to each watcher who has alerts on.
import { sendPush } from "../_shared/apns.ts";
import { admin, env, json } from "../_shared/util.ts";

type Ep = { season_number: number; episode_number: number; air_date: string | null; name?: string };

async function tmdbShow(id: number): Promise<{ name: string; last_episode_to_air: Ep | null } | null> {
  const key = env("TMDB_API_KEY");
  const bearer = key.length > 60 && key.includes(".");
  const url = `https://api.themoviedb.org/3/tv/${id}?language=en-US${bearer ? "" : `&api_key=${key}`}`;
  const res = await fetch(url, { headers: bearer ? { Authorization: `Bearer ${key}` } : {} });
  return res.ok ? await res.json() : null;
}

Deno.serve(async (req) => {
  if (req.headers.get("Authorization") !== `Bearer ${env("SUPABASE_SERVICE_ROLE_KEY")}`) return json({ error: "forbidden" }, 403);
  const db = admin();

  const { data: watching, error } = await db.from("library_items").select("show_id,user_id,show_name").eq("status", "watching").limit(50000);
  if (error) return json({ error: error.message }, 500);
  const byShow = new Map<number, string[]>();
  for (const row of watching ?? []) byShow.set(row.show_id, [...(byShow.get(row.show_id) ?? []), row.user_id]);

  const now = Date.now();
  let sent = 0, announced = 0, pruned = 0;
  for (const [showId, users] of byShow) {
    const show = await tmdbShow(showId);
    const ep = show?.last_episode_to_air;
    if (!show || !ep?.air_date) continue;
    const aired = Date.parse(`${ep.air_date}T00:00:00Z`);
    if (!(aired <= now && now - aired < 36 * 3600 * 1000)) continue;

    // Claim the episode first so concurrent runs never double-send.
    const { error: claimErr } = await db.from("notified_episodes")
      .insert({ show_id: showId, season_number: ep.season_number, episode_number: ep.episode_number });
    if (claimErr) continue; // already announced
    announced++;

    const { data: recipients } = await db.from("profiles").select("id").in("id", users).eq("notify_new_episodes", true);
    const ids = (recipients ?? []).map((r) => r.id);
    if (!ids.length) continue;
    const { data: tokens } = await db.from("device_tokens").select("token,sandbox").in("user_id", ids);
    for (const t of tokens ?? []) {
      const r = await sendPush(t.token, t.sandbox, {
        aps: { alert: { title: show.name, body: `Episode ${ep.episode_number} is out now. Mark it watched in KDramaVerse.` }, sound: "default" },
        show_id: showId,
      });
      if (r.ok) sent++;
      else if (r.status === 410 || r.reason === "BadDeviceToken" || r.reason === "Unregistered") {
        await db.from("device_tokens").delete().eq("token", t.token);
        pruned++;
      }
    }
  }
  return json({ shows: byShow.size, announced, sent, pruned });
});
