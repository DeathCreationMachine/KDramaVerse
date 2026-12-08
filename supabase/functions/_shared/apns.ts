import { appleJWT, env } from "./util.ts";

let cached: { token: string; at: number } | null = null;

/** APNs provider token; Apple wants it refreshed at most every 20–60 minutes. */
async function providerToken(): Promise<string> {
  if (cached && Date.now() - cached.at < 40 * 60 * 1000) return cached.token;
  const token = await appleJWT(env("APNS_PRIVATE_KEY"), env("APNS_KEY_ID"), {}, env("APNS_TEAM_ID"));
  cached = { token, at: Date.now() };
  return token;
}

export type PushResult = { ok: boolean; status: number; reason?: string };

export async function sendPush(deviceToken: string, sandbox: boolean, payload: Record<string, unknown>): Promise<PushResult> {
  const host = sandbox ? "https://api.sandbox.push.apple.com" : "https://api.push.apple.com";
  const res = await fetch(`${host}/3/device/${deviceToken}`, {
    method: "POST",
    headers: {
      authorization: `bearer ${await providerToken()}`,
      "apns-topic": env("APNS_TOPIC", "com.khalidsaif.dramaverse"),
      "apns-push-type": "alert",
      "apns-priority": "10",
      "content-type": "application/json",
    },
    body: JSON.stringify(payload),
  });
  if (res.ok) return { ok: true, status: res.status };
  const body = await res.json().catch(() => ({}));
  return { ok: false, status: res.status, reason: body.reason };
}
