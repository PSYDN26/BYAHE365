// Shared wrapper for write endpoints (orders, rider grab).
// It checks the method, the session, the Idempotency-Key header and the JSON
// body, then runs the handler. Handlers call one food.* SQL function, which
// owns the rules and the idempotency record in the same transaction.
import { createClient } from "npm:@supabase/supabase-js@2";
import { corsHeaders, fail, json } from "./http.ts";

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

export function isUuid(v: unknown): v is string {
  return typeof v === "string" && UUID.test(v);
}

export type ActionContext = {
  userId: string;
  key: string;
  body: Record<string, unknown>;
  raw: string;
};

/** The SQL functions return {http_status, body}. */
export function fromSql(result: { http_status: number; body: unknown }): Response {
  return json(result.http_status, result.body);
}

export async function sha256Hex(text: string): Promise<string> {
  const digest = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(text));
  return Array.from(new Uint8Array(digest), (b) => b.toString(16).padStart(2, "0")).join("");
}

/** Rule errors raised inside SQL (smart service areas), shown to the person as is. */
export const RULE_ERRORS: Record<string, [number, string]> = {
  beyond_store_limit: [422, "This store does not deliver that far. Choose a store nearer to you."],
  no_riders_online: [409, "No riders are online near you right now. Please try again in a few minutes."],
  service_not_offered: [422, "This service is not available in this area yet."],
  area_closed: [409, "Delivery in this area is closed right now. Please try again during service hours."],
  quote_mismatch: [409, "The delivery fee changed. Please check the new fee."],
  outside_service_area: [422, "We do not deliver there yet."],
};

/** Maps a raised SQL rule error to a clear response, or null. */
export function ruleError(message: string): Response | null {
  for (const [code, [status, text]] of Object.entries(RULE_ERRORS)) {
    if (message.includes(code)) return fail(status, code, text);
  }
  return null;
}

export function action(handler: (ctx: ActionContext) => Promise<Response>): (req: Request) => Promise<Response> {
  return async (req) => {
    if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
    if (req.method !== "POST") return fail(405, "method_not_allowed", "Use POST.");

    const key = req.headers.get("Idempotency-Key");
    if (!isUuid(key)) return fail(400, "no_idempotency_key", "Bad request.");

    const token = req.headers.get("Authorization")?.replace(/^Bearer\s+/i, "");
    if (!token) return fail(401, "no_session", "Please sign in again.");
    const admin = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, {
      auth: { persistSession: false, autoRefreshToken: false },
    });
    const { data } = await admin.auth.getUser(token);
    const userId = data?.user?.id;
    if (!userId) return fail(401, "no_session", "Please sign in again.");

    const raw = await req.text();
    if (raw.length > 32_000) return fail(413, "too_large", "Bad request.");
    let body: unknown;
    try {
      body = JSON.parse(raw);
    } catch {
      return fail(400, "bad_json", "Bad request.");
    }
    if (typeof body !== "object" || body === null || Array.isArray(body)) return fail(400, "bad_request", "Bad request.");

    try {
      return await handler({ userId, key: key.toLowerCase(), body: body as Record<string, unknown>, raw });
    } catch (e) {
      const known = ruleError(e instanceof Error ? e.message : String(e));
      if (known) return known;
      console.error(e instanceof Error ? e.message : e);
      return fail(500, "server_error", "Something went wrong. Please try again.");
    }
  };
}
