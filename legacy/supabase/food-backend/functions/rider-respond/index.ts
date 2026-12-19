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

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response(null, { status: 200, headers: corsHeaders });

  const json = (data: unknown, status = 200) =>
    new Response(JSON.stringify(data), { status, headers: { ...corsHeaders, "Content-Type": "application/json" } });

  try {
    const claims = await verifyToken(req);
    const { assignment_id, response } = await req.json();

    if (!assignment_id || !["accept", "decline"].includes(response)) {
      return json({ error: "assignment_id and response (accept|decline) are required" }, 400);
    }

    const now = new Date().toISOString();

    const { data: assignment } = await supabase
      .from("rider_assignments")
      .select("*")
      .eq("id", assignment_id)
      .eq("rider_byahe_id", claims.byahe_id)
      .eq("outcome", "pending")
      .maybeSingle();

    if (!assignment) return json({ error: "Assignment not found or already responded" }, 404);

    if (new Date(now) > new Date(assignment.accept_deadline)) {
      await supabase.from("rider_assignments").update({ outcome: "timeout", responded_at: now }).eq("id", assignment_id);
      return json({ success: true, action_taken: "timeout_expired" });
    }

    if (response === "decline") {
      await supabase.from("rider_assignments").update({ outcome: "declined", responded_at: now }).eq("id", assignment_id);
      return json({ success: true, action_taken: "declined" });
    }

    const { data: updated, error: updateErr } = await supabase
      .from("orders")
      .update({ status: "assigned", assigned_at: now, rider_name: claims.byahe_id, assignment_state: null })
      .eq("id", assignment.order_id)
      .in("status", ["ready"])
      .select("*, restaurants!inner(latitude, longitude)")
      .single();

    if (updateErr || !updated) {
      await supabase.from("rider_assignments").update({ outcome: "cancelled" }).eq("id", assignment_id);
      return json({ error: "Order is no longer available" }, 409);
    }

    await supabase.from("rider_assignments").update({ outcome: "accepted", responded_at: now }).eq("id", assignment_id);

    const deliveryAddr = updated.delivery_address as any;
    const restaurant = (updated as any).restaurants;
    let etaMins = 30;
    if (restaurant?.latitude && restaurant?.longitude && deliveryAddr?.latitude && deliveryAddr?.longitude) {
      const etaResult = await osrmRoute(restaurant.longitude, restaurant.latitude, deliveryAddr.longitude, deliveryAddr.latitude).catch(() => null);
      etaMins = etaResult
        ? Math.ceil(etaResult.duration_sec / 60)
        : haversineEtaMinutes(haversineKm(restaurant.latitude, restaurant.longitude, deliveryAddr.latitude, deliveryAddr.longitude));
    }

    const slaLog = (updated.sla_log as any) ?? { phases: {} };
    if (slaLog.phases.rider_assignment) slaLog.phases.rider_assignment.completed_at = now;
    slaLog.phases.delivery = {
      started_at: now,
      deadline_at: new Date(Date.now() + etaMins * 60000).toISOString(),
      completed_at: null,
      sla_minutes: etaMins,
      breached: false,
    };

    await supabase.from("orders").update({
      sla_log: slaLog,
      delivery_eta_minutes: etaMins,
      delivery_distance_km: assignment.distance_km,
    }).eq("id", assignment.order_id);

    const { data: rider } = await supabase.from("riders").select("active_order_count").eq("byahe_id", claims.byahe_id).maybeSingle();
    await supabase.from("riders").update({
      active_order_count: (rider?.active_order_count ?? 0) + 1,
      status: "busy",
    }).eq("byahe_id", claims.byahe_id);

    return json({ success: true, action_taken: "assigned", order_id: assignment.order_id });
  } catch (e: any) {
    return json({ error: e.message }, e.message === "Missing token" ? 401 : 400);
  }
});
