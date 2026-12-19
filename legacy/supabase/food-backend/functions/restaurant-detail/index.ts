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
    const url = new URL(req.url);
    const slug = url.searchParams.get("slug");
    if (!slug) return json({ error: "slug is required" }, 400);

    const { data: restaurant, error } = await supabase
      .from("restaurants")
      .select("*")
      .eq("slug", slug)
      .single();

    if (error || !restaurant) return json({ error: "Restaurant not found" }, 404);

    // Only owner can see inactive/suspended restaurant
    const isMerchant = claims.roles.includes("merchant");
    if (restaurant.status !== "active" && restaurant.owner_byahe_id !== claims.byahe_id) {
      return json({ error: "Restaurant not found" }, 404);
    }

    // Load menu
    const { data: categories } = await supabase
      .from("menu_categories")
      .select("*")
      .eq("restaurant_id", restaurant.id)
      .order("sort_order");

    const { data: items } = await supabase
      .from("menu_items")
      .select("*")
      .eq("restaurant_id", restaurant.id)
      .order("sort_order");

    // Attach items to categories (filter unavailable for customers)
    const isOwner = restaurant.owner_byahe_id === claims.byahe_id;
    const menu = (categories ?? []).map((cat) => ({
      ...cat,
      items: (items ?? []).filter(
        (i) => i.category_id === cat.id && (isOwner || i.is_available)
      ),
    }));

    // Compute is_open
    const nowPH = new Date(new Date().toLocaleString("en-US", { timeZone: "Asia/Manila" }));
    const dayKey = ["sun","mon","tue","wed","thu","fri","sat"][nowPH.getDay()];
    const curMin = nowPH.getHours() * 60 + nowPH.getMinutes();
    const slot = restaurant.operating_hours?.[dayKey];
    let is_open = false;
    if (slot) {
      const [oh, om] = slot.open.split(":").map(Number);
      const [ch, cm] = slot.close.split(":").map(Number);
      is_open = curMin >= oh * 60 + om && curMin < ch * 60 + cm;
    }

    return json({ restaurant: { ...restaurant, is_open, menu } });
  } catch (e: any) {
    return json({ error: e.message }, e.message === "Missing token" ? 401 : 400);
  }
});
