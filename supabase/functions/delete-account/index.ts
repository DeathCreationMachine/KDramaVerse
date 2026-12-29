// In-app account deletion (App Store Guideline 5.1.1(v)). Deletes avatar files and all KDramaVerse data.
// The login is shared with Send Him Missions: if this person also has a Send Him Missions account, only the
// KDramaVerse data is removed and the login stays. Otherwise the auth user is deleted (every table cascades).
import { admin, callerId, decodeJWSPayload, json } from "../_shared/util.ts";

Deno.serve(async (req) => {
  if (req.method !== "POST") return json({ error: "method" }, 405);
  const uid = await callerId(req);
  if (!uid) return json({ error: "unauthorized" }, 401);
  const db = admin();

  const { data: files } = await db.storage.from("avatars").list(uid, { limit: 1000 });
  if (files?.length) await db.storage.from("avatars").remove(files.map((f) => `${uid}/${f.name}`));

  const { data: deleteLogin, error: rpcError } = await db.rpc("app_delete_account", { p_uid: uid, p_app: "kdv", p_session: sessionId(req) });
  if (rpcError) return json({ error: rpcError.message }, 500);
  if (deleteLogin !== false) {
    const { error } = await db.auth.admin.deleteUser(uid);
    if (error) return json({ error: error.message }, 500);
  }
  return json({ deleted: true });
});

function sessionId(req: Request): string | null {
  try {
    const token = (req.headers.get("Authorization") ?? "").replace(/^Bearer\s+/i, "");
    return decodeJWSPayload<{ session_id?: string }>(token).session_id ?? null;
  } catch { return null; }
}
