import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "jsr:@supabase/supabase-js@2";
import { verify } from "https://deno.land/x/djwt@v3.0.0/mod.ts";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Methods": "GET, POST, PUT, DELETE, OPTIONS",
  "Access-Control-Allow-Headers": "Content-Type, Authorization, X-Client-Info, Apikey",
};

const supabase = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);

async function verifyToken(req: Request) {
  const auth = req.headers.get("Authorization") ?? "";
  const token = auth.replace("Bearer ", "").trim();
  if (!token) throw new Error("Missing token");
  const key = await crypto.subtle.importKey("raw", new TextEncoder().encode(Deno.env.get("BYAHE_JWT_SECRET")!), { name: "HMAC", hash: "SHA-256" }, false, ["verify"]);
  return await verify(token, key) as { sub: string; byahe_id: string; roles: string[] };
}

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response(null, { status: 200, headers: corsHeaders });
  const json = (data: unknown, status = 200) => new Response(JSON.stringify(data), { status, headers: { ...corsHeaders, "Content-Type": "application/json" } });

  try {
    const claims = await verifyToken(req);
    const id = new URL(req.url).searchParams.get("id");
    if (!id) return json({ error: "id is required" }, 400);

    const { data: order, error } = await supabase
      .from("orders")
      .select("*, restaurant:restaurants(id, name, cover_url, municipality, latitude, longitude)")
      .eq("id", id)
      .single();

    if (error || !order) return json({ error: "Order not found" }, 404);

    // Verify ownership (customer or merchant of the restaurant)
    const isCustomer = order.customer_byahe_id === claims.byahe_id;
    const isMerchant = claims.roles.includes("merchant");
    if (!isCustomer && !isMerchant) return json({ error: "Forbidden" }, 403);

    // Attach live rider coordinates when order is in transit
    let rider_lat: number | null = null;
    let rider_lng: number | null = null;
    if (order.rider_byahe_id && ["assigned", "on_the_way"].includes(order.status)) {
      const { data: rider } = await supabase
        .from("riders")
        .select("last_lat, last_lng")
        .eq("byahe_id", order.rider_byahe_id)
        .maybeSingle();
      rider_lat = rider?.last_lat ?? null;
      rider_lng = rider?.last_lng ?? null;
    }

    return json({ order: { ...order, rider_lat, rider_lng } });
  } catch (e: any) {
    return json({ error: e.message }, e.message === "Missing token" ? 401 : 400);
  }
});
