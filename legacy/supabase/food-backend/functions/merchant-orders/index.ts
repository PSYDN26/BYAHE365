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
    if (!claims.roles.includes("merchant")) return json({ error: "Forbidden" }, 403);

    const { data: restaurant } = await supabase.from("restaurants").select("id").eq("owner_byahe_id", claims.byahe_id).single();
    if (!restaurant) return json({ error: "No restaurant found" }, 404);

    const url = new URL(req.url);
    const orderId = url.searchParams.get("id");

    // Single order detail
    if (orderId) {
      const { data: order, error } = await supabase
        .from("orders")
        .select("*")
        .eq("id", orderId)
        .eq("restaurant_id", restaurant.id)
        .single();
      if (error || !order) return json({ error: "Order not found" }, 404);
      return json({ order });
    }

    // Order list
    const statusFilter = url.searchParams.get("status");
    let query = supabase.from("orders").select("*").eq("restaurant_id", restaurant.id).order("created_at", { ascending: false });

    if (statusFilter === "active") {
      query = query.in("status", ["pending", "accepted", "preparing", "ready", "assigned", "on_the_way"]);
    }

    const { data: orders, error } = await query.limit(100);
    if (error) throw error;
    return json({ orders: orders ?? [] });
  } catch (e: any) {
    return json({ error: e.message }, e.message === "Missing token" ? 401 : 400);
  }
});
