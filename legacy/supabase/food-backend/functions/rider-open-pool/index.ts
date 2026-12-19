import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "jsr:@supabase/supabase-js@2";
import { verify } from "https://deno.land/x/djwt@v3.0.0/mod.ts";
import { haversineKm } from "../_shared/osrm.ts";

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

    const { data: rider } = await supabase
      .from("riders")
      .select("city_psgc, last_lat, last_lng")
      .eq("byahe_id", claims.byahe_id)
      .maybeSingle();

    if (!rider) return json({ error: "Rider profile not found" }, 404);

    const { data: orders } = await supabase
      .from("orders")
      .select(`
        id, created_at, items, total, delivery_fee,
        delivery_address,
        restaurants!inner(name, street_address, city_psgc, latitude, longitude)
      `)
      .eq("assignment_state", "open_pool")
      .eq("restaurants.city_psgc", rider.city_psgc)
      .in("status", ["ready"]);

    const poolOrders = (orders ?? []).map((o: any) => {
      const restaurant = o.restaurants;
      let distance_km: number | null = null;
      if (rider.last_lat && rider.last_lng && restaurant?.latitude && restaurant?.longitude) {
        distance_km = parseFloat(haversineKm(
          rider.last_lat, rider.last_lng,
          restaurant.latitude, restaurant.longitude
        ).toFixed(2));
      }
      return {
        id: o.id,
        restaurant_name: restaurant?.name ?? "Restaurant",
        restaurant_address: restaurant?.street_address ?? "",
        delivery_address_short: (o.delivery_address as any)?.street ?? "",
        distance_km,
        earning: Number(o.delivery_fee) * 0.7,
        items_count: (o.items as any[])?.length ?? 0,
        pool_since: o.created_at,
      };
    });

    return json({ orders: poolOrders });
  } catch (e: any) {
    return json({ error: e.message }, e.message === "Missing token" ? 401 : 400);
  }
});
