import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "jsr:@supabase/supabase-js@2";
import { verify } from "https://deno.land/x/djwt@v3.0.0/mod.ts";
import { osrmTable, haversineKm } from "../_shared/osrm.ts";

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
    // Internal function — called from merchant-order-status with service role key
    // Allow both service role (no JWT) and normal JWT
    let byaheId: string | null = null;
    try {
      const claims = await verifyToken(req);
      byaheId = claims.byahe_id;
    } catch {
      // Allow service role calls without JWT
    }

    const { order_id } = await req.json();
    if (!order_id) return json({ error: "order_id required" }, 400);

    const { data: order } = await supabase
      .from("orders")
      .select("*, restaurants!inner(latitude, longitude, city_psgc)")
      .eq("id", order_id)
      .maybeSingle();

    if (!order) return json({ error: "Order not found" }, 404);
    if (!["ready"].includes(order.status)) return json({ action: "already_processed", order_id });

    const restaurant = (order as any).restaurants;
    const cityPsgc = restaurant?.city_psgc ?? (order.delivery_address as any)?.city_psgc;

    const fiveMinAgo = new Date(Date.now() - 5 * 60000).toISOString();
    const { data: riders } = await supabase
      .from("riders")
      .select("id, byahe_id, display_name, last_lat, last_lng, active_order_count, rating, last_seen_at")
      .eq("city_psgc", cityPsgc)
      .eq("status", "online")
      .lt("active_order_count", 3)
      .gte("last_seen_at", fiveMinAgo);

    if (!riders?.length) {
      await supabase.from("orders").update({ assignment_state: "open_pool" }).eq("id", order_id);
      return json({ action: "escalated_to_open_pool", order_id });
    }

    const ridersWithLocation = riders.filter((r) => r.last_lat && r.last_lng);
    let durationsSeconds: number[] | null = null;

    if (ridersWithLocation.length > 0 && restaurant?.latitude && restaurant?.longitude) {
      durationsSeconds = await osrmTable(
        ridersWithLocation.map((r) => ({ lng: r.last_lng!, lat: r.last_lat! })),
        { lng: restaurant.longitude, lat: restaurant.latitude }
      );
    }

    const scored = ridersWithLocation.map((rider, idx) => {
      let distKm: number;
      if (durationsSeconds?.[idx] != null) {
        distKm = (durationsSeconds![idx] / 3600) * 30;
      } else {
        distKm = haversineKm(rider.last_lat!, rider.last_lng!, restaurant.latitude, restaurant.longitude) * 1.35;
      }
      const idleMinutes = rider.last_seen_at
        ? Math.floor((Date.now() - new Date(rider.last_seen_at).getTime()) / 60000)
        : 0;
      const score = 100 - (distKm * 15) + (idleMinutes * 1) - (rider.active_order_count * 30) + (rider.rating * 5);
      return { rider, distKm, score };
    });

    scored.sort((a, b) => b.score - a.score);
    const top = scored.slice(0, 5);

    const now = new Date().toISOString();
    const acceptDeadline = new Date(Date.now() + 30000).toISOString();

    for (let i = 0; i < top.length; i++) {
      const { rider, distKm, score } = top[i];
      await supabase.from("rider_assignments").insert({
        order_id,
        rider_byahe_id: rider.byahe_id,
        offered_at: now,
        accept_deadline: acceptDeadline,
        outcome: "pending",
        tier: "auto_assign",
        rank: i + 1,
        score: parseFloat(score.toFixed(2)),
        distance_km: parseFloat(distKm.toFixed(2)),
      });
    }

    return json({
      action: "offered",
      order_id,
      candidates: top.length,
      top_rider: top[0]?.rider.display_name ?? null,
    });
  } catch (e: any) {
    return json({ error: e.message }, 400);
  }
});
