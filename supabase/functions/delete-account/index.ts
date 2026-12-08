// In-app account deletion (App Store Guideline 5.1.1(v)). Deletes avatar files, then the auth user;
// every table cascades from profiles → auth.users.
import { admin, callerId, json } from "../_shared/util.ts";

Deno.serve(async (req) => {
  if (req.method !== "POST") return json({ error: "method" }, 405);
  const uid = await callerId(req);
  if (!uid) return json({ error: "unauthorized" }, 401);
  const db = admin();

  const { data: files } = await db.storage.from("avatars").list(uid, { limit: 1000 });
  if (files?.length) await db.storage.from("avatars").remove(files.map((f) => `${uid}/${f.name}`));

  const { error } = await db.auth.admin.deleteUser(uid);
  if (error) return json({ error: error.message }, 500);
  return json({ deleted: true });
});
