// POST /turn-usage -> { configured, month, bytes, free_bytes }
// Call relay (TURN) use this month, for the admin dashboard. Managers and up.
// Reads Cloudflare analytics with a read-only token; never returns secrets.
import { createClient } from "npm:@supabase/supabase-js@2";
import { db } from "../_shared/db.ts";
import { corsHeaders, fail, json } from "../_shared/http.ts";
import { FREE_BYTES, manilaMonth, sumUsage, usageQuery } from "../_shared/turn.ts";

const allowed = new Set(["admin_manager", "admin_executive", "super_admin"]);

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
  const [p] = await db()<{ role: string; status: string }[]>`
    select role::text, status::text from core.profiles where id = ${userId}::uuid`;
  if (!p || p.status !== "active" || !allowed.has(p.role)) return fail(403, "not_allowed", "Managers and up only.");

  const month = manilaMonth(new Date());
  const account = Deno.env.get("CLOUDFLARE_ACCOUNT_ID");
  const analytics = Deno.env.get("CLOUDFLARE_ANALYTICS_TOKEN");
  const relay = Boolean(Deno.env.get("TURN_KEY_ID"));
  if (!account || !analytics) {
    return json(200, { configured: false, relay, month: month.label, bytes: null, free_bytes: FREE_BYTES });
  }
  try {
    const r = await fetch("https://api.cloudflare.com/client/v4/graphql", {
      method: "POST",
      headers: { Authorization: `Bearer ${analytics}`, "Content-Type": "application/json" },
      body: usageQuery(account, month.from, month.to),
      signal: AbortSignal.timeout(8000),
    });
    const bytes = sumUsage(await r.json());
    return json(200, { configured: true, relay, month: month.label, bytes, free_bytes: FREE_BYTES });
  } catch (e) {
    console.error(`turn-usage: ${(e as Error).message}`);
    return fail(502, "usage_unavailable", "Cloudflare usage is not available right now.");
  }
});
