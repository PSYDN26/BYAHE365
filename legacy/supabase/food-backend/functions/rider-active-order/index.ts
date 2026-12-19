import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "jsr:@supabase/supabase-js@2";
import { verify } from "https://deno.land/x/djwt@v3.0.0/mod.ts";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Methods": "GET, POST, OPTIONS",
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
  return await verify(token, key) as { sub: string; byahe_id: string };
}

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response(null, { status: 200, headers: corsHeaders });

  const json = (data: unknown, status = 200) =>
    new Response(JSON.stringify(data), { status, headers: { ...corsHeaders, "Content-Type": "application/json" } });

  try {
    const claims = await verifyToken(req);

    // Fetch the most recent active order for this rider (assigned or on_the_way).
    // Try rider_byahe_id first; fall back to rider_name for legacy orders.
    let { data: rows } = await supabase
      .from("orders")
      .select("id, status, items, restaurant_id, delivery_address, est_prep_minutes, delivery_distance_km, delivery_eta_minutes")
      .eq("rider_byahe_id", claims.byahe_id)
      .in("status", ["assigned", "on_the_way"])
      .order("assigned_at", { ascending: false })
      .limit(1);

    if (!rows?.length) {
      const { data: fallback } = await supabase
        .from("orders")
        .select("id, status, items, restaurant_id, delivery_address, est_prep_minutes, delivery_distance_km, delivery_eta_minutes")
        .eq("rider_name", claims.byahe_id)
        .in("status", ["assigned", "on_the_way"])
        .order("assigned_at", { ascending: false })
        .limit(1);
      rows = fallback;
    }

    const order = rows?.[0] ?? null;

    if (!order) return json({ active_order: null });

    const { data: restaurant } = await supabase
      .from("restaurants")
      .select("name, street_address, latitude, longitude")
      .eq("id", order.restaurant_id)
      .maybeSingle();

    const active_order = {
      order_id: order.id,
      status: order.status,
      restaurant_name: restaurant?.name ?? "Restaurant",
      restaurant_address: restaurant?.street_address ?? "",
      restaurant_lat: restaurant?.latitude ?? null,
      restaurant_lng: restaurant?.longitude ?? null,
      customer_name: (order.delivery_address as any)?.label ?? "Customer",
      customer_phone: (order.delivery_address as any)?.phone ?? "",
      delivery_address: (order.delivery_address as any)?.street ?? "",
      delivery_lat: (order.delivery_address as any)?.latitude ?? null,
      delivery_lng: (order.delivery_address as any)?.longitude ?? null,
      items_summary: ((order.items as any[]) ?? [])
        .map((i: any) => `${i.quantity}x ${i.item_name}`)
        .join(", "),
      earning: 85,
      distance_km: (order as any).delivery_distance_km ?? null,
      eta_minutes: (order as any).delivery_eta_minutes ?? null,
      assigned_at: (order as any).assigned_at ?? new Date().toISOString(),
    };

    return json({ active_order });
  } catch (e: any) {
    return json({ error: e.message }, e.message === "Missing token" ? 401 : 400);
  }
});
