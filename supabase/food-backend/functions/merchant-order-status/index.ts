import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "jsr:@supabase/supabase-js@2";
import { verify } from "https://deno.land/x/djwt@v3.0.0/mod.ts";
import { SlaLog, makePhase, completePhase } from "../_shared/sla.ts";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Methods": "GET, POST, PUT, DELETE, OPTIONS",
  "Access-Control-Allow-Headers": "Content-Type, Authorization, X-Client-Info, Apikey",
};

const supabase = createClient(
  Deno.env.get("SUPABASE_URL")!,
  Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!
);

async function verifyToken(req: Request) {
  const auth = req.headers.get("Authorization") ?? "";
  const token = auth.replace("Bearer ", "").trim();
  if (!token) throw new Error("Missing token");
  const secret = Deno.env.get("BYAHE_JWT_SECRET")!;
  const key = await crypto.subtle.importKey(
    "raw", new TextEncoder().encode(secret),
    { name: "HMAC", hash: "SHA-256" }, false, ["verify"]
  );
  const payload = await verify(token, key);
  return payload as { sub: string; byahe_id: string; roles: string[] };
}

// Merchant-allowed transitions only (rider transitions handled by rider-order-update)
const TRANSITIONS: Record<string, string[]> = {
  pending:    ["accepted", "cancelled"],
  accepted:   ["preparing", "cancelled"],
  preparing:  ["ready"],
  ready:      ["assigned"],
  assigned:   ["on_the_way"],
  on_the_way: ["delivered"],
};

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response(null, { status: 200, headers: corsHeaders });

  const json = (data: unknown, status = 200) =>
    new Response(JSON.stringify(data), { status, headers: { ...corsHeaders, "Content-Type": "application/json" } });

  try {
    const claims = await verifyToken(req);
    if (!claims.roles.includes("merchant")) return json({ error: "Forbidden" }, 403);

    const body = await req.json();
    const { order_id, status, est_prep_minutes, rider_name, rider_phone } = body;
    if (!order_id || !status) return json({ error: "order_id and status are required" }, 400);

    const { data: restaurant } = await supabase.from("restaurants").select("id").eq("owner_byahe_id", claims.byahe_id).single();
    if (!restaurant) return json({ error: "No restaurant found for this merchant" }, 404);

    const { data: order } = await supabase.from("orders").select("*").eq("id", order_id).eq("restaurant_id", restaurant.id).single();
    if (!order) return json({ error: "Order not found" }, 404);

    const allowed = TRANSITIONS[order.status] ?? [];
    if (!allowed.includes(status)) {
      return json({ error: `Cannot transition from ${order.status} to ${status}` }, 400);
    }

    const now = new Date().toISOString();
    const updates: Record<string, unknown> = { status };

    // ── SLA phase transitions ─────────────────────────────────────────────────
    const slaLog: SlaLog = (order.sla_log as SlaLog) ?? {
      phases: {},
      cycle_started_at: now,
      cycle_completed_at: null,
      total_eta_minutes: null,
      total_cycle_minutes: null,
    };

    if (status === "accepted") {
      updates.accepted_at = now;
      if (est_prep_minutes) updates.est_prep_minutes = Number(est_prep_minutes);
      if (slaLog.phases.merchant_acceptance) {
        slaLog.phases.merchant_acceptance = completePhase(slaLog.phases.merchant_acceptance, now);
      }
      const prepMins = Number(est_prep_minutes) || 15;
      slaLog.phases.preparation = makePhase(now, prepMins);
      updates.sla_log = slaLog;
    }

    if (status === "ready") {
      updates.ready_at = now;
      if (slaLog.phases.preparation) {
        slaLog.phases.preparation = completePhase(slaLog.phases.preparation, now);
      }
      slaLog.phases.rider_assignment = makePhase(now, 5);
      updates.sla_log = slaLog;
      updates.assignment_state = "auto_assign";
    }

    if (status === "assigned") {
      updates.assigned_at = now;
      if (rider_name) updates.rider_name = rider_name;
      if (rider_phone) updates.rider_phone = rider_phone;
    }

    if (status === "on_the_way") updates.on_the_way_at = now;

    if (status === "delivered") {
      updates.delivered_at = now;
      if (slaLog.phases.delivery) {
        slaLog.phases.delivery = completePhase(slaLog.phases.delivery, now);
      }
      slaLog.cycle_completed_at = now;
      if (slaLog.cycle_started_at) {
        slaLog.total_cycle_minutes = Math.round(
          (new Date(now).getTime() - new Date(slaLog.cycle_started_at).getTime()) / 60000
        );
      }
      updates.sla_log = slaLog;
    }

    const { data: updated, error } = await supabase.from("orders").update(updates).eq("id", order_id).select().single();
    if (error) throw error;

    // ── Trigger rider assignment when order is ready ──────────────────────────
    if (status === "ready") {
      const triggerUrl = `${Deno.env.get("SUPABASE_URL")}/functions/v1/rider-assignment-trigger`;
      fetch(triggerUrl, {
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          "Authorization": `Bearer ${Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")}`,
        },
        body: JSON.stringify({ order_id }),
      }).catch(() => {});
    }

    return json({ order: updated });
  } catch (e: any) {
    return json({ error: e.message }, e.message === "Missing token" ? 401 : 400);
  }
});
