import { createClient, type SupabaseClient } from "npm:@supabase/supabase-js@2";
import { importPKCS8, SignJWT } from "npm:jose@5";

export const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { "Content-Type": "application/json" } });

export function env(name: string, fallback?: string): string {
  const v = Deno.env.get(name) ?? fallback;
  if (!v) throw new Error(`Missing env ${name}`);
  return v;
}

/** Service-role client (bypasses RLS). Never expose this key to the app. */
export function admin(): SupabaseClient {
  return createClient(env("SUPABASE_URL"), env("SUPABASE_SERVICE_ROLE_KEY"), { auth: { persistSession: false } });
}

/** Resolves the calling user from the request's JWT. */
export async function callerId(req: Request): Promise<string | null> {
  const auth = req.headers.get("Authorization") ?? "";
  const client = createClient(env("SUPABASE_URL"), env("SUPABASE_ANON_KEY"), {
    global: { headers: { Authorization: auth } },
    auth: { persistSession: false },
  });
  const { data } = await client.auth.getUser();
  return data.user?.id ?? null;
}

/** ES256 JWT signed with an Apple .p8 key (APNs and App Store Server API). */
export async function appleJWT(p8: string, keyId: string, claims: Record<string, unknown>, issuer: string, audience?: string) {
  const key = await importPKCS8(p8.replace(/\\n/g, "\n"), "ES256");
  let jwt = new SignJWT(claims).setProtectedHeader({ alg: "ES256", kid: keyId, typ: "JWT" }).setIssuer(issuer).setIssuedAt();
  if (audience) jwt = jwt.setAudience(audience).setExpirationTime("20m");
  return await jwt.sign(key);
}

export function decodeJWSPayload<T>(jws: string): T {
  const part = jws.split(".")[1].replace(/-/g, "+").replace(/_/g, "/");
  return JSON.parse(new TextDecoder().decode(Uint8Array.from(atob(part + "=".repeat((4 - part.length % 4) % 4)), (c) => c.charCodeAt(0))));
}
