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
    const { order_id } = await req.json();
    if (!order_id) return json({ error: "order_id required" }, 400);

    const { data: rider } = await supabase
      .from("riders")
      .select("id, byahe_id, city_psgc, last_lat, last_lng, active_order_count, max_capacity")
      .eq("byahe_id", claims.byahe_id)
      .maybeSingle();

    if (!rider) return json({ error: "Rider profile not found" }, 404);
    if (rider.active_order_count >= rider.max_capacity) {
      return json({ error: "You have reached your maximum active order capacity" }, 400);
    }

    const { data: updated, error: updateErr } = await supabase
      .from("orders")
      .update({
        assignment_state: null,
        status: "assigned",
        assigned_at: new Date().toISOString(),
        rider_byahe_id: claims.byahe_id,
        rider_name: claims.byahe_id,
      })
      .eq("id", order_id)
      .eq("assignment_state", "open_pool")
      .eq("status", "ready")
      .select("*, restaurants!inner(name, street_address, latitude, longitude)")
      .single();

    if (updateErr || !updated) {
      return json({ error: "Order is no longer available in the pool" }, 409);
    }

    const now = new Date().toISOString();
    let distance_km: number | null = null;
    const restaurant = (updated as any).restaurants;

    if (rider.last_lat && rider.last_lng && restaurant?.latitude && restaurant?.longitude) {
      const osrmResult = await osrmRoute(rider.last_lng, rider.last_lat, restaurant.longitude, restaurant.latitude).catch(() => null);
      distance_km = osrmResult
        ? parseFloat(osrmResult.distance_km.toFixed(2))
        : parseFloat((haversineKm(rider.last_lat, rider.last_lng, restaurant.latitude, restaurant.longitude) * 1.35).toFixed(2));
    }

    const deliveryAddr = updated.delivery_address as any;
    let etaMins = 30;
    if (restaurant?.latitude && restaurant?.longitude && deliveryAddr?.latitude && deliveryAddr?.longitude) {
      const etaResult = await osrmRoute(restaurant.longitude, restaurant.latitude, deliveryAddr.longitude, deliveryAddr.latitude).catch(() => null);
      etaMins = etaResult
        ? Math.ceil(etaResult.duration_sec / 60)
        : haversineEtaMinutes(haversineKm(restaurant.latitude, restaurant.longitude, deliveryAddr.latitude, deliveryAddr.longitude));
    }

    await supabase.from("rider_assignments").insert({
      order_id,
      rider_byahe_id: claims.byahe_id,
      offered_at: now,
      accept_deadline: now,
      responded_at: now,
      outcome: "manual_grab",
      tier: "open_pool",
      distance_km,
    });

    const slaLog = (updated.sla_log as any) ?? { phases: {}, cycle_started_at: now };
    if (slaLog.phases.rider_assignment) {
      slaLog.phases.rider_assignment.completed_at = now;
    }
    slaLog.phases.delivery = {
      started_at: now,
      deadline_at: new Date(Date.now() + etaMins * 60000).toISOString(),
      completed_at: null,
      sla_minutes: etaMins,
      breached: false,
    };

    await supabase.from("orders").update({
      sla_log: slaLog,
      delivery_distance_km: distance_km,
      delivery_eta_minutes: etaMins,
    }).eq("id", order_id);

    await supabase.from("riders").update({
      active_order_count: rider.active_order_count + 1,
      status: "busy",
    }).eq("byahe_id", claims.byahe_id);

    return json({ success: true, message: "Order assigned to you. Head to pickup location." });
  } catch (e: any) {
    return json({ error: e.message }, e.message === "Missing token" ? 401 : 400);
  }
});
