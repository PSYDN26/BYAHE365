import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "jsr:@supabase/supabase-js@2";
import { corsHeaders, handleCors } from "../_shared/cors.ts";
import { ok, err } from "../_shared/responses.ts";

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
    "raw",
    enc.encode(secret),
    { name: "HMAC", hash: "SHA-256" },
    false,
    ["sign"]
  );
  const sig = new Uint8Array(await crypto.subtle.sign("HMAC", key, enc.encode(data)));
  return `${data}.${base64url(sig)}`;
}

async function verifyPassword(password: string, stored: string): Promise<boolean> {
  const parts = stored.split(":");
  if (parts[0] !== "pbkdf2" || parts.length !== 3) return false;
  const salt = new Uint8Array((parts[1].match(/.{2}/g) || []).map((b) => parseInt(b, 16)));
  const storedHash = parts[2];
  const encoder = new TextEncoder();
  const keyMaterial = await crypto.subtle.importKey(
    "raw", encoder.encode(password), { name: "PBKDF2" }, false, ["deriveBits"]
  );
  const derivedBits = await crypto.subtle.deriveBits(
    { name: "PBKDF2", salt, iterations: 100000, hash: "SHA-256" },
    keyMaterial,
    256
  );
  const hashHex = Array.from(new Uint8Array(derivedBits))
    .map((b) => b.toString(16).padStart(2, "0"))
    .join("");
  return hashHex === storedHash;
}

function detectDeviceType(ua: string | null): string | null {
  if (!ua) return null;
  if (/mobile/i.test(ua) && !/tablet|ipad/i.test(ua)) return "mobile";
  if (/tablet|ipad/i.test(ua)) return "tablet";
  return "desktop";
}

Deno.serve(async (req: Request) => {
  const corsResponse = handleCors(req);
  if (corsResponse) return corsResponse;

  if (req.method !== "POST") {
    return err("Method not allowed", 405);
  }

  try {
    const { email, password } = await req.json();

    if (!email || !password) {
      return err("email and password are required", 400);
    }

    const supabaseUrl = Deno.env.get("SUPABASE_URL")!;
    const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
    const jwtSecret = Deno.env.get("BYAHE_JWT_SECRET") || serviceRoleKey;
    const supabase = createClient(supabaseUrl, serviceRoleKey);

    const { data: user, error: userError } = await supabase
      .from("users")
      .select("id, byahe_id, email, password_hash, status")
      .eq("email", email.toLowerCase().trim())
      .maybeSingle();

    if (!user || userError) {
      return err("Invalid email or password", 401);
    }

    if (user.status === "suspended") {
      return err("Account suspended", 403);
    }

    const valid = await verifyPassword(password, user.password_hash);
    if (!valid) {
      return err("Invalid email or password", 401);
    }

    const [profileRes, rolesRes] = await Promise.all([
      supabase.from("profiles").select("display_name, avatar_url, kyc_status").eq("user_id", user.id).maybeSingle(),
      supabase.from("user_roles").select("role_name").eq("user_id", user.id),
    ]);

    const roleNames = (rolesRes.data || []).map((r) => r.role_name);

    // Deactivate all previous sessions
    const now = new Date().toISOString();
    await supabase
      .from("user_sessions")
      .update({ is_active: false, revoked_at: now })
      .eq("user_id", user.id)
      .eq("is_active", true);

    // Create new session with device metadata
    const sessionId = crypto.randomUUID();
    const expiresAt = new Date(Date.now() + 7 * 24 * 60 * 60 * 1000).toISOString();
    const userAgent = req.headers.get("user-agent") || null;
    const ipAddress =
      req.headers.get("x-forwarded-for")?.split(",")[0]?.trim() ||
      req.headers.get("x-real-ip") ||
      null;

    await supabase.from("user_sessions").insert({
      user_id: user.id,
      session_id: sessionId,
      user_agent: userAgent,
      ip_address: ipAddress,
      device_type: detectDeviceType(userAgent),
      login_at: now,
      last_seen_at: now,
      expires_at: expiresAt,
      is_active: true,
    });

    // Issue JWT with sid claim
    const nowEpoch = Math.floor(Date.now() / 1000);
    const token = await signJwt(
      {
        sub: user.id,
        sid: sessionId,
        byahe_id: user.byahe_id,
        email: user.email,
        name: profileRes.data?.display_name || "",
        roles: roleNames,
        iss: "byahe365-core",
        iat: nowEpoch,
        exp: nowEpoch + 7 * 24 * 60 * 60,
      },
      jwtSecret
    );

    return ok({
      token,
      user: {
        id: user.id,
        byahe_id: user.byahe_id,
        email: user.email,
        phone: user.phone || null,
        display_name: profileRes.data?.display_name || "",
        avatar_url: profileRes.data?.avatar_url || null,
        kyc_status: profileRes.data?.kyc_status || "none",
        roles: roleNames,
      },
    });
  } catch (e) {
    return err("Internal server error", 500, String(e));
  }
});
