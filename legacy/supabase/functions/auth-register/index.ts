import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "jsr:@supabase/supabase-js@2";
import { handleCors } from "../_shared/cors.ts";
import { ok, err } from "../_shared/responses.ts";
import { logAudit } from "../_shared/auth.ts";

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

async function hashPassword(password: string): Promise<string> {
  const encoder = new TextEncoder();
  const salt = crypto.getRandomValues(new Uint8Array(16));
  const keyMaterial = await crypto.subtle.importKey(
    "raw", encoder.encode(password), { name: "PBKDF2" }, false, ["deriveBits"]
  );
  const derivedBits = await crypto.subtle.deriveBits(
    { name: "PBKDF2", salt, iterations: 100000, hash: "SHA-256" }, keyMaterial, 256
  );
  const saltHex = Array.from(salt).map((b) => b.toString(16).padStart(2, "0")).join("");
  const hashHex = Array.from(new Uint8Array(derivedBits)).map((b) => b.toString(16).padStart(2, "0")).join("");
  return `pbkdf2:${saltHex}:${hashHex}`;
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

  if (req.method !== "POST") return err("Method not allowed", 405);

  try {
    const { email, password, phone, display_name } = await req.json();

    if (!email || !password || !display_name) {
      return err("email, password, and display_name are required", 400);
    }

    const supabaseUrl = Deno.env.get("SUPABASE_URL")!;
    const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
    const jwtSecret = Deno.env.get("BYAHE_JWT_SECRET") || serviceRoleKey;
    const supabase = createClient(supabaseUrl, serviceRoleKey);

    const { data: existing } = await supabase
      .from("users")
      .select("id")
      .eq("email", email.toLowerCase().trim())
      .maybeSingle();

    if (existing) return err("Email already registered", 409);

    const passwordHash = await hashPassword(password);
    const { data: byaheId, error: seqError } = await supabase.rpc("generate_byahe_id");
    const finalByaheId = seqError || !byaheId ? `BYAHE-${String(Date.now()).slice(-6)}` : byaheId;

    const { data: user, error: userError } = await supabase
      .from("users")
      .insert({
        byahe_id: finalByaheId,
        email: email.toLowerCase().trim(),
        password_hash: passwordHash,
        phone: phone || null,
      })
      .select("id, byahe_id, email")
      .single();

    if (userError) return err("Failed to create user", 500, userError.message);

    await supabase.from("profiles").insert({ user_id: user.id, display_name: display_name.trim() });
    await supabase.from("user_roles").insert({ user_id: user.id, role_name: "customer" });

    await logAudit(supabase, {
      actor_id: user.id,
      actor_byahe_id: user.byahe_id,
      actor_name: display_name.trim(),
      action: "user.register",
      details: { email: user.email },
    });

    // Create first session with device metadata
    const sessionId = crypto.randomUUID();
    const now = new Date().toISOString();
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

    const nowEpoch = Math.floor(Date.now() / 1000);
    const token = await signJwt(
      {
        sub: user.id,
        sid: sessionId,
        byahe_id: user.byahe_id,
        email: user.email,
        name: display_name.trim(),
        roles: ["customer"],
        iss: "byahe365-core",
        iat: nowEpoch,
        exp: nowEpoch + 7 * 24 * 60 * 60,
      },
      jwtSecret
    );

    return ok(
      {
        token,
        user: {
          id: user.id,
          byahe_id: user.byahe_id,
          email: user.email,
          phone: phone || null,
          display_name: display_name.trim(),
          avatar_url: null,
          kyc_status: "none",
          roles: ["customer"],
        },
      },
      201
    );
  } catch (e) {
    return err("Internal server error", 500, String(e));
  }
});
