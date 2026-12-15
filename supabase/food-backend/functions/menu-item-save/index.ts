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

    const body = await req.json();
    const { id, restaurant_id, category_id, name, description, price, image_url, is_available, sort_order } = body;
    if (!restaurant_id || !category_id || !name || price == null) return json({ error: "restaurant_id, category_id, name, price are required" }, 400);

    // Verify ownership
    const { data: rest } = await supabase.from("restaurants").select("id").eq("id", restaurant_id).eq("owner_byahe_id", claims.byahe_id).single();
    if (!rest) return json({ error: "Forbidden" }, 403);

    const payload = { restaurant_id, category_id, name, description: description ?? "", price: Number(price), image_url: image_url ?? null, is_available: is_available ?? true, sort_order: sort_order ?? 0 };

    let item;
    if (id) {
      const { data, error } = await supabase.from("menu_items").update(payload).eq("id", id).select().single();
      if (error) throw error;
      item = data;
    } else {
      const { data, error } = await supabase.from("menu_items").insert(payload).select().single();
      if (error) throw error;
      item = data;
    }

    return json({ item });
  } catch (e: any) {
    return json({ error: e.message }, e.message === "Missing token" ? 401 : 400);
  }
});
