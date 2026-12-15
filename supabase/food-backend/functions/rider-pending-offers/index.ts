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
    const now = new Date().toISOString();

    // Expire timed-out pending offers before returning
    await supabase
      .from("rider_assignments")
      .update({ outcome: "timeout" })
      .eq("rider_byahe_id", claims.byahe_id)
      .eq("outcome", "pending")
      .lt("accept_deadline", now);

    const { data: assignments } = await supabase
      .from("rider_assignments")
      .select("id, order_id, offered_at, accept_deadline, distance_km, score")
      .eq("rider_byahe_id", claims.byahe_id)
      .eq("outcome", "pending")
      .gt("accept_deadline", now)
      .order("offered_at", { ascending: true })
      .limit(5);

    if (!assignments?.length) return json({ offers: [] });

    const orderIds = assignments.map((a) => a.order_id);
    const { data: orders } = await supabase
      .from("orders")
      .select("id, status, items, delivery_fee, delivery_address, restaurants!inner(name, street_address, latitude, longitude)")
      .in("id", orderIds)
      .in("status", ["ready"]);

    const orderMap = new Map((orders ?? []).map((o: any) => [o.id, o]));

    const offers = assignments
      .map((a) => {
        const order = orderMap.get(a.order_id);
        if (!order) return null;
        const restaurant = (order as any).restaurants;
        return {
          assignment_id: a.id,
          order_id: a.order_id,
          restaurant_name: restaurant?.name ?? "Restaurant",
          restaurant_address: restaurant?.street_address ?? "",
          delivery_address_short: (order.delivery_address as any)?.street ?? "",
          items_count: (order.items as any[])?.length ?? 0,
          earning: Number(order.delivery_fee) * 0.7,
          distance_km: a.distance_km,
          offered_at: a.offered_at,
          accept_deadline: a.accept_deadline,
        };
      })
      .filter(Boolean);

    return json({ offers });
  } catch (e: any) {
    return json({ error: e.message }, e.message === "Missing token" ? 401 : 400);
  }
});
