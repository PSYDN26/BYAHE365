import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "jsr:@supabase/supabase-js@2";
import { verify } from "https://deno.land/x/djwt@v3.0.0/mod.ts";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Methods": "GET, POST, PUT, DELETE, OPTIONS",
  "Access-Control-Allow-Headers": "Content-Type, Authorization, X-Client-Info, Apikey",
};

const supabase = createClient(
  Deno.env.get("SUPABASE_URL")!,
  Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!
);

const ORDER_SELECT =
  "id, status, items, restaurant_id, delivery_address, est_prep_minutes, delivery_distance_km, delivery_eta_minutes";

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
  return payload as { sub: string; byahe_id: string; name?: string; roles: string[] };
}

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response(null, { status: 200, headers: corsHeaders });

  const json = (data: unknown, status = 200) =>
    new Response(JSON.stringify(data), { status, headers: { ...corsHeaders, "Content-Type": "application/json" } });

  try {
    const claims = await verifyToken(req);
    const { latitude, longitude, status: newStatus, city_psgc: incomingCityPsgc } = await req.json();

    const now = new Date().toISOString();
    const updates: Record<string, unknown> = {
      last_lat: latitude,
      last_lng: longitude,
      last_seen_at: now,
      updated_at: now,
    };
    if (newStatus) updates.status = newStatus;

    let { data: rider } = await supabase
      .from("riders")
      .update(updates)
      .eq("byahe_id", claims.byahe_id)
      .select()
      .maybeSingle();

    if (!rider && claims.roles.includes("delivery_rider")) {
      const { data: newRider } = await supabase
        .from("riders")
        .upsert({
          byahe_id: claims.byahe_id,
          display_name: (claims as any).name || claims.byahe_id,
          phone: "",
          city_psgc: incomingCityPsgc || "",
          status: newStatus || "online",
          last_lat: latitude,
          last_lng: longitude,
          last_seen_at: now,
          updated_at: now,
        }, { onConflict: "byahe_id", ignoreDuplicates: false })
        .select()
        .single();
      rider = newRider;
    }

    if (!rider) return json({ error: "Rider profile not found" }, 404);

    if (!rider.city_psgc && incomingCityPsgc) {
      await supabase.from("riders").update({ city_psgc: incomingCityPsgc }).eq("byahe_id", claims.byahe_id);
      rider = { ...rider, city_psgc: incomingCityPsgc };
    }

    // Use limit(1) + order to avoid maybeSingle() failing silently on multiple rows.
    // Try rider_byahe_id first; fall back to rider_name for legacy grabbed orders.
    let { data: orderRows } = await supabase
      .from("orders")
      .select(ORDER_SELECT)
      .eq("rider_byahe_id", claims.byahe_id)
      .in("status", ["assigned", "on_the_way"])
      .order("assigned_at", { ascending: false })
      .limit(1);

    if (!orderRows?.length) {
      const { data: fallbackRows } = await supabase
        .from("orders")
        .select(ORDER_SELECT)
        .eq("rider_name", claims.byahe_id)
        .in("status", ["assigned", "on_the_way"])
        .order("assigned_at", { ascending: false })
        .limit(1);
      orderRows = fallbackRows;
    }

    const activeOrder = orderRows?.[0] ?? null;

    let active_order = null;
    if (activeOrder) {
      const { data: restaurant } = await supabase
        .from("restaurants")
        .select("name, street_address, latitude, longitude")
        .eq("id", activeOrder.restaurant_id)
        .maybeSingle();

      active_order = {
        order_id: activeOrder.id,
        status: activeOrder.status,
        restaurant_name: restaurant?.name ?? "Restaurant",
        restaurant_address: restaurant?.street_address ?? "",
        restaurant_lat: restaurant?.latitude ?? null,
        restaurant_lng: restaurant?.longitude ?? null,
        customer_name: (activeOrder.delivery_address as any)?.label ?? "Customer",
        customer_phone: (activeOrder.delivery_address as any)?.phone ?? "",
        delivery_address: (activeOrder.delivery_address as any)?.street ?? "",
        delivery_lat: (activeOrder.delivery_address as any)?.latitude ?? null,
        delivery_lng: (activeOrder.delivery_address as any)?.longitude ?? null,
        items_summary: ((activeOrder.items as any[]) ?? [])
          .map((i: any) => `${i.quantity}x ${i.item_name}`)
          .join(", "),
        earning: 85,
        distance_km: (activeOrder as any).delivery_distance_km ?? null,
        eta_minutes: (activeOrder as any).delivery_eta_minutes ?? null,
        assigned_at: now,
      };
    }

    return json({ success: true, rider_id: rider.id, active_order });
  } catch (e: any) {
    return json({ error: e.message }, e.message === "Missing token" ? 401 : 400);
  }
});
