// POST /call-ice { call_id } -> { ice_servers, relay }
// Short-lived Cloudflare TURN credentials for one call, only for the two
// people on it. Without TURN secrets it answers free STUN only (relay=false),
// so calls still work on most networks.
import { createClient } from "npm:@supabase/supabase-js@2";
import { isUuid } from "../_shared/action.ts";
import { db } from "../_shared/db.ts";
import { corsHeaders, fail, json } from "../_shared/http.ts";
import { cleanIce, STUN_ONLY } from "../_shared/turn.ts";

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return fail(405, "method_not_allowed", "Use POST.");
  const token = req.headers.get("Authorization")?.replace(/^Bearer\s+/i, "");
  if (!token) return fail(401, "no_session", "Please sign in again.");
  const admin = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, {
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const { data } = await admin.auth.getUser(token);
  const userId = data?.user?.id;
  if (!userId) return fail(401, "no_session", "Please sign in again.");

  let callId: unknown;
  try {
    callId = (await req.json())?.call_id;
  } catch {
    return fail(400, "bad_json", "Bad request.");
  }
  if (!isUuid(callId)) return fail(400, "bad_request", "Bad request.");

  const rows = await db()`select 1 from food.calls where id = ${callId}::uuid
    and ${userId}::uuid in (caller_id, callee_id) and status in ('ringing', 'active')`;
  if (rows.length === 0) return fail(403, "not_allowed", "This call is over.");

  const keyId = Deno.env.get("TURN_KEY_ID");
  const secret = Deno.env.get("TURN_KEY_SECRET");
  if (!keyId || !secret) return json(200, { ice_servers: STUN_ONLY, relay: false });
  try {
    const r = await fetch(`https://rtc.live.cloudflare.com/v1/turn/keys/${keyId}/credentials/generate-ice-servers`, {
      method: "POST",
      headers: { Authorization: `Bearer ${secret}`, "Content-Type": "application/json" },
      body: JSON.stringify({ ttl: 3600, customIdentifier: callId }),
      signal: AbortSignal.timeout(5000),
    });
    const ice = r.ok ? cleanIce(await r.json()) : [];
    if (ice.length === 0) {
      console.error(`call-ice: Cloudflare answered ${r.status}`);
      return json(200, { ice_servers: STUN_ONLY, relay: false });
    }
    return json(200, { ice_servers: ice, relay: true });
  } catch (e) {
    console.error(`call-ice: ${(e as Error).message}`);
    return json(200, { ice_servers: STUN_ONLY, relay: false });
  }
});
