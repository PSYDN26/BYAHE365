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

    const { data: orders } = await supabase
      .from("orders")
      .select("id, status, items, delivery_address, delivery_distance_km, delivery_eta_minutes, delivery_fee, assigned_at, delivered_at, restaurants!inner(name, street_address)")
      .eq("rider_name", claims.byahe_id)
      .eq("status", "delivered")
      .order("delivered_at", { ascending: false })
      .limit(100);

    const deliveries = (orders ?? []).map((o: any) => ({
      order_id: o.id,
      status: o.status,
      restaurant_name: o.restaurants?.name ?? "Restaurant",
      restaurant_address: o.restaurants?.street_address ?? "",
      delivery_address: (o.delivery_address as any)?.street ?? "",
      delivery_lat: (o.delivery_address as any)?.latitude ?? null,
      delivery_lng: (o.delivery_address as any)?.longitude ?? null,
      items_summary: ((o.items as any[]) ?? []).map((i: any) => `${i.quantity}x ${i.item_name}`).join(", "),
      earning: Number(o.delivery_fee) * 0.7,
      distance_km: o.delivery_distance_km ?? null,
      eta_minutes: o.delivery_eta_minutes ?? null,
      assigned_at: o.assigned_at,
    }));

    return json({ deliveries });
  } catch (e: any) {
    return json({ error: e.message }, e.message === "Missing token" ? 401 : 400);
  }
});
