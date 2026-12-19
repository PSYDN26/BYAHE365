export interface JwtPayload {
  sub: string;
  sid: string;
  byahe_id: string;
  email: string;
  name: string;
  roles: string[];
  iss: string;
  iat: number;
  exp: number;
}

export class AuthError extends Error {
  public status: number;
  public code: string;

  constructor(message: string, status: number, code: string) {
    super(message);
    this.status = status;
    this.code = code;
  }
}

function base64urlDecode(str: string): Uint8Array {
  const padded = str + "=".repeat((4 - (str.length % 4)) % 4);
  const binary = atob(padded.replace(/-/g, "+").replace(/_/g, "/"));
  const bytes = new Uint8Array(binary.length);
  for (let i = 0; i < binary.length; i++) bytes[i] = binary.charCodeAt(i);
  return bytes;
}

export async function verifyJwt(token: string, secret: string): Promise<JwtPayload | null> {
  try {
    const parts = token.split(".");
    if (parts.length !== 3) return null;

    const enc = new TextEncoder();
    const key = await crypto.subtle.importKey(
      "raw",
      enc.encode(secret),
      { name: "HMAC", hash: "SHA-256" },
      false,
      ["verify"]
    );
    const data = `${parts[0]}.${parts[1]}`;
    const signature = base64urlDecode(parts[2]);
    const valid = await crypto.subtle.verify("HMAC", key, signature, enc.encode(data));
    if (!valid) return null;

    const payload = JSON.parse(new TextDecoder().decode(base64urlDecode(parts[1])));

    if (!payload.sub || !payload.sid || !payload.iss) return null;
    if (payload.iss !== "byahe365-core") return null;
    if (payload.exp && payload.exp < Math.floor(Date.now() / 1000)) return null;

    return payload as JwtPayload;
  } catch {
    return null;
  }
}

// deno-lint-ignore no-explicit-any
export async function requireAuth(req: Request, supabase: any, secret: string): Promise<JwtPayload> {
  const authHeader = req.headers.get("Authorization");
  if (!authHeader?.startsWith("Bearer ")) {
    throw new AuthError("Missing token", 401, "MISSING_TOKEN");
  }

  const token = authHeader.slice(7);
  const payload = await verifyJwt(token, secret);
  if (!payload) {
    throw new AuthError("Invalid or expired token", 401, "TOKEN_INVALID");
  }

  const { data: session } = await supabase
    .from("user_sessions")
    .select("id, is_active")
    .eq("session_id", payload.sid)
    .maybeSingle();

  // Only reject if the session row exists AND has been explicitly revoked.
  // A missing row means the JWT predates the sessions table — allow it through.
  if (session && !session.is_active) {
    throw new AuthError("Session has been revoked", 401, "SESSION_INVALID");
  }

  // Fire-and-forget last_seen_at update
  supabase
    .from("user_sessions")
    .update({ last_seen_at: new Date().toISOString() })
    .eq("session_id", payload.sid)
    .then(() => {})
    .catch(() => {});

  return payload;
}

// deno-lint-ignore no-explicit-any
export async function checkPermission(supabase: any, roles: string[], permission: string): Promise<boolean> {
  if (roles.includes("super_admin")) return true;
  const { data } = await supabase
    .from("role_permissions")
    .select("role_name")
    .eq("permission_name", permission)
    .in("role_name", roles)
    .limit(1);
  return (data?.length ?? 0) > 0;
}

// deno-lint-ignore no-explicit-any
export async function logAudit(supabase: any, entry: Record<string, unknown>): Promise<void> {
  try {
    await supabase.from("audit_log").insert(entry);
  } catch {
    // audit failures never break the main flow
  }
}
