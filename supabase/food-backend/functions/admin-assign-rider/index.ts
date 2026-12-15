import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "jsr:@supabase/supabase-js@2";
import { verify } from "https://deno.land/x/djwt@v3.0.0/mod.ts";
import { osrmRoute, haversineKm, haversineEtaMinutes } from "../_shared/osrm.ts";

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

const ADMIN_ROLES = ["admin", "super_admin", "admin_manager", "admin_executive"];

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response(null, { status: 200, headers: corsHeaders });

  const json = (data: unknown, status = 200) =>
    new Response(JSON.stringify(data), { status, headers: { ...corsHeaders, "Content-Type": "application/json" } });

  try {
    const claims = await verifyToken(req);
    if (!claims.roles.some((r) => ADMIN_ROLES.includes(r))) return json({ error: "Forbidden" }, 403);

    const { order_id, rider_byahe_id, notes, create_pending_offer } = await req.json();
    if (!order_id || !rider_byahe_id) return json({ error: "order_id and rider_byahe_id are required" }, 400);

    const now = new Date().toISOString();

    const { data: rider } = await supabase
      .from("riders")
      .select("*")
      .eq("byahe_id", rider_byahe_id)
      .maybeSingle();

    if (!rider) return json({ error: "Rider not found" }, 404);

    const { data: order } = await supabase
      .from("orders")
      .select("*, restaurants!inner(latitude, longitude)")
      .eq("id", order_id)
      .maybeSingle();

    if (!order) return json({ error: "Order not found" }, 404);
    if (!["pending", "ready"].includes(order.status)) {
      return json({ error: "Order cannot be manually assigned in its current state" }, 400);
    }

    // --- Pending offer mode (create_pending_offer: true) ---
    // Creates a 5-minute pending offer the rider must accept.
    // Order status stays unchanged until the rider accepts via rider-respond.
    if (create_pending_offer) {
      if (order.status !== "ready") {
        return json({ error: "Pending offers can only be created for orders with status 'ready'" }, 400);
      }

      // Cancel any existing pending offers for this order+rider to avoid duplicates
      await supabase
        .from("rider_assignments")
        .update({ outcome: "cancelled" })
        .eq("order_id", order_id)
        .eq("rider_byahe_id", rider_byahe_id)
        .eq("outcome", "pending");

      const acceptDeadline = new Date(Date.now() + 5 * 60000).toISOString(); // 5 minutes

      await supabase.from("rider_assignments").insert({
        order_id,
        rider_byahe_id,
        offered_at: now,
        accept_deadline: acceptDeadline,
        responded_at: null,
        outcome: "pending",
        tier: "admin_manual",
        notes: notes || null,
      });

      // Mark order so auto-trigger doesn't try to reassign it
      await supabase.from("orders").update({ assignment_state: "admin_pending" }).eq("id", order_id);

      return json({
        success: true,
        message: "Pending offer sent to rider. Awaiting acceptance (5-minute window).",
        deadline: acceptDeadline,
      });
    }

    // --- Direct assignment mode (legacy / create_pending_offer: false) ---
    const restaurant = (order as any).restaurants;
    const deliveryAddr = order.delivery_address as any;
    let etaMins = 30;
    if (restaurant?.latitude && restaurant?.longitude && deliveryAddr?.latitude && deliveryAddr?.longitude) {
      const etaResult = await osrmRoute(restaurant.longitude, restaurant.latitude, deliveryAddr.longitude, deliveryAddr.latitude).catch(() => null);
      etaMins = etaResult
        ? Math.ceil(etaResult.duration_sec / 60)
        : haversineEtaMinutes(haversineKm(restaurant.latitude, restaurant.longitude, deliveryAddr.latitude, deliveryAddr.longitude));
    }

    const slaLog = (order.sla_log as any) ?? { phases: {} };
    if (slaLog.phases.rider_assignment) slaLog.phases.rider_assignment.completed_at = now;
    slaLog.phases.delivery = {
      started_at: now,
      deadline_at: new Date(Date.now() + etaMins * 60000).toISOString(),
      completed_at: null,
      sla_minutes: etaMins,
      breached: false,
    };

    await supabase.from("orders").update({
      status: "assigned",
      assigned_at: now,
      rider_name: rider_byahe_id,
      assignment_state: null,
      sla_log: slaLog,
      delivery_eta_minutes: etaMins,
    }).eq("id", order_id);

    await supabase.from("rider_assignments").insert({
      order_id,
      rider_byahe_id,
      offered_at: now,
      accept_deadline: now,
      responded_at: now,
      outcome: "admin_assigned",
      tier: "admin_manual",
      notes,
    });

    await supabase.from("riders").update({
      active_order_count: rider.active_order_count + 1,
      status: "busy",
    }).eq("byahe_id", rider_byahe_id);

    return json({ success: true, message: "Rider assigned and notified." });
  } catch (e: any) {
    return json({ error: e.message }, e.message === "Missing token" ? 401 : 400);
  }
});
