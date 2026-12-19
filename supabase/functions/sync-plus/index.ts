// Verifies a KDramaVerse Plus subscription with the App Store Server API and mirrors it to profiles.is_plus
// (which unlocks GIF avatars, name colors and Plus badges server-side). Called by the app after purchases,
// restores and launches. Needs an App Store Connect "In-App Purchase" API key.
import { admin, appleJWT, callerId, decodeJWSPayload, env, json } from "../_shared/util.ts";

const PRODUCTS = ["com.khalidsaif.dramaverse.plus.monthly", "com.khalidsaif.dramaverse.plus.yearly"];
type Tx = { originalTransactionId: string; productId: string; expiresDate?: number; appAccountToken?: string; revocationDate?: number };
type StatusResponse = { environment: string; data: { lastTransactions: { originalTransactionId: string; status: number; signedTransactionInfo: string }[] }[] };

// Apple answers the PRODUCTION App Store Server API with 401 (empty body) for an app that is not yet
// available on the App Store, even when the In-App Purchase key itself is valid (the sandbox API accepts
// the same token). TestFlight / App Review purchases live in sandbox, so a 401 or 404 from production
// must fall through to sandbox instead of failing. Only when every environment rejects the token (401)
// is it treated as a real credentials error.
async function lookup(txId: string): Promise<StatusResponse | null> {
  const bundleId = env("APPSTORE_BUNDLE_ID", "com.khalidsaif.dramaverse");
  const token = await appleJWT(env("APPSTORE_PRIVATE_KEY"), env("APPSTORE_KEY_ID"), { bid: bundleId }, env("APPSTORE_ISSUER_ID"), "appstoreconnect-v1");
  let unauthorized = 0;
  const hosts = ["https://api.storekit.itunes.apple.com", "https://api.storekit-sandbox.itunes.apple.com"];
  for (const host of hosts) {
    const res = await fetch(`${host}/inApps/v1/subscriptions/${encodeURIComponent(txId)}`, { headers: { Authorization: `Bearer ${token}` } });
    if (res.ok) return await res.json();
    if (res.status === 401) { unauthorized++; await res.body?.cancel(); continue; }
    if (res.status === 404) { await res.body?.cancel(); continue; }
    // 4000006 "Invalid transaction id": not a subscription id Apple knows, i.e. not found here.
    if (res.status === 400 && (await res.text()).includes("4000006")) continue;
    throw new Error(`App Store Server API ${res.status}`);
  }
  if (unauthorized === hosts.length) throw new Error("App Store Server API 401");
  return null;
}

Deno.serve(async (req) => {
  const uid = await callerId(req);
  if (!uid) return json({ error: "unauthorized" }, 401);
  const db = admin();
  const body = await req.json().catch(() => ({}));

  const { data: existing } = await db.from("subscriptions").select("original_transaction_id").eq("user_id", uid).maybeSingle();
  const txId: string | undefined = body.original_transaction_id ?? existing?.original_transaction_id;

  let active = false, expires: string | null = null, product: string | null = null, status: number | null = null, environment: string | null = null;
  if (txId) {
    // A subscription can only be linked to one account.
    const { data: owner } = await db.from("subscriptions").select("user_id").eq("original_transaction_id", txId).maybeSingle();
    if (owner && owner.user_id !== uid) return json({ error: "subscription_linked_to_another_account" }, 409);

    const res = await lookup(txId);
    const last = res?.data.flatMap((g) => g.lastTransactions).find((t) => t.originalTransactionId === txId);
    if (last) {
      const tx = decodeJWSPayload<Tx>(last.signedTransactionInfo);
      if (tx.appAccountToken && tx.appAccountToken.toLowerCase() !== uid.toLowerCase()) return json({ error: "account_mismatch" }, 409);
      status = last.status;
      product = tx.productId;
      expires = tx.expiresDate ? new Date(tx.expiresDate).toISOString() : null;
      environment = res!.environment;
      active = PRODUCTS.includes(tx.productId) && (last.status === 1 || last.status === 4) && !tx.revocationDate;
      await db.from("subscriptions").upsert({ user_id: uid, original_transaction_id: txId, product_id: product, status, expires_at: expires, environment, updated_at: new Date().toISOString() });
    }
  }

  const patch: Record<string, unknown> = { is_plus: active, plus_expires_at: active ? expires : null };
  if (!active) Object.assign(patch, { name_color: "standard", aura: "none" });
  await db.from("profiles").update(patch).eq("id", uid);
  if (!active) await db.from("profiles").update({ avatar_url: null, avatar_is_gif: false }).eq("id", uid).eq("avatar_is_gif", true);
  await db.rpc("award_badges", { uid });
  return json({ is_plus: active, expires_at: expires, product_id: product, status });
});
