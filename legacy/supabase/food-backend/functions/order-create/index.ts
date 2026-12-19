import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "jsr:@supabase/supabase-js@2";
import { verify } from "https://deno.land/x/djwt@v3.0.0/mod.ts";
import { initSlaLog } from "../_shared/sla.ts";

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

const DELIVERY_FEE = 49;

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response(null, { status: 200, headers: corsHeaders });

  const json = (data: unknown, status = 200) =>
    new Response(JSON.stringify(data), { status, headers: { ...corsHeaders, "Content-Type": "application/json" } });

  try {
    const claims = await verifyToken(req);
    const body = await req.json();
    const { restaurant_id, items, delivery_address, special_instructions } = body;

    if (!restaurant_id || !items?.length || !delivery_address?.street ||
        !delivery_address?.barangay_psgc || !delivery_address?.city_psgc ||
        !delivery_address?.province_psgc || !delivery_address?.region_psgc) {
      return json({ error: "restaurant_id, items, and full PSGC delivery_address are required" }, 400);
    }

    const { data: restaurant } = await supabase.from("restaurants").select("id, name, cover_url, city_psgc").eq("id", restaurant_id).eq("status", "active").single();
    if (!restaurant) return json({ error: "Restaurant is not available" }, 400);

    const itemIds = items.map((i: any) => i.menu_item_id);
    const { data: dbItems } = await supabase.from("menu_items").select("id, name, price, is_available").in("id", itemIds).eq("restaurant_id", restaurant_id);

    const dbItemMap = new Map((dbItems ?? []).map((i) => [i.id, i]));
    const snapshotItems = [];
    let subtotal = 0;

    for (const item of items) {
      const dbItem = dbItemMap.get(item.menu_item_id);
      if (!dbItem) return json({ error: `Item not found: ${item.menu_item_id}` }, 400);
      if (!dbItem.is_available) return json({ error: `${dbItem.name} is currently unavailable` }, 400);
      const qty = Math.max(1, parseInt(item.quantity));
      const price = Number(dbItem.price);
      snapshotItems.push({ menu_item_id: dbItem.id, item_name: dbItem.name, unit_price: price, quantity: qty });
      subtotal += price * qty;
    }

    const total = subtotal + DELIVERY_FEE;
    const now = new Date().toISOString();

    const { data: order, error: orderErr } = await supabase.from("orders").insert({
      customer_byahe_id: claims.byahe_id,
      restaurant_id,
      items: snapshotItems,
      subtotal,
      delivery_fee: DELIVERY_FEE,
      total,
      delivery_address,
      special_instructions: special_instructions ?? null,
      sla_log: initSlaLog(now),
    }).select().single();

    if (orderErr) throw orderErr;

    const orderItems = snapshotItems.map((i) => ({
      order_id: order.id,
      menu_item_id: i.menu_item_id,
      item_name: i.item_name,
      unit_price: i.unit_price,
      quantity: i.quantity,
      subtotal: i.unit_price * i.quantity,
    }));
    await supabase.from("order_items").insert(orderItems);

    return json({ order: { ...order, restaurant } });
  } catch (e: any) {
    return json({ error: e.message }, e.message === "Missing token" ? 401 : 400);
  }
});
