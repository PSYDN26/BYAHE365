import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "jsr:@supabase/supabase-js@2";
import { handleCors } from "../_shared/cors.ts";
import { ok, err } from "../_shared/responses.ts";
import { requireAuth, AuthError } from "../_shared/auth.ts";

function base64url(data: Uint8Array): string {
  let str = "";
  for (const byte of data) str += String.fromCharCode(byte);
  return btoa(str).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

async function signJwt(payload: Record<string, unknown>, secret: string): Promise<string> {
  const header = { alg: "HS256", typ: "JWT" };
  const enc = new TextEncoder();
  const headerB64 = base64url(enc.encode(JSON.stringify(header)));
  const payloadB64 = base64url(enc.encode(JSON.stringify(payload)));
  const data = `${headerB64}.${payloadB64}`;
  const key = await crypto.subtle.importKey(
    "raw", enc.encode(secret), { name: "HMAC", hash: "SHA-256" }, false, ["sign"]
  );
  const sig = new Uint8Array(await crypto.subtle.sign("HMAC", key, enc.encode(data)));
  return `${data}.${base64url(sig)}`;
}

Deno.serve(async (req: Request) => {
  const corsResponse = handleCors(req);
  if (corsResponse) return corsResponse;

  if (req.method !== "POST") return err("Method not allowed", 405);

  try {
    const supabaseUrl = Deno.env.get("SUPABASE_URL")!;
    const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
    const jwtSecret = Deno.env.get("BYAHE_JWT_SECRET") || serviceRoleKey;
    const supabase = createClient(supabaseUrl, serviceRoleKey);

    // Validate current session — refresh preserves the existing sid
    const payload = await requireAuth(req, supabase, jwtSecret);

    const { data: user } = await supabase
      .from("users")
      .select("id, byahe_id, email, status")
      .eq("id", payload.sub)
      .single();

    if (!user || user.status === "suspended") {
      return err("User not found or suspended", 401);
    }

    const [profileRes, rolesRes] = await Promise.all([
      supabase.from("profiles").select("display_name").eq("user_id", user.id).maybeSingle(),
      supabase.from("user_roles").select("role_name").eq("user_id", user.id),
    ]);

    const roleNames = (rolesRes.data || []).map((r) => r.role_name);

    // Issue new JWT — sid is preserved from the current valid session
    const now = Math.floor(Date.now() / 1000);
    const newToken = await signJwt(
      {
        sub: user.id,
        sid: payload.sid,
        byahe_id: user.byahe_id,
        email: user.email,
        name: profileRes.data?.display_name || "",
        roles: roleNames,
        iss: "byahe365-core",
        iat: now,
        exp: now + 7 * 24 * 60 * 60,
      },
      jwtSecret
    );

    return ok({ token: newToken });
  } catch (e) {
    if (e instanceof AuthError) return err(e.message, e.status);
    return err("Internal server error", 500, String(e));
  }
});
