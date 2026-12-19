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

    const { menu_item_id, is_available } = await req.json();
    if (!menu_item_id || is_available == null) return json({ error: "menu_item_id and is_available required" }, 400);

    // Verify ownership via join
    const { data: item } = await supabase.from("menu_items").select("id, restaurant_id").eq("id", menu_item_id).single();
    if (!item) return json({ error: "Item not found" }, 404);
    const { data: rest } = await supabase.from("restaurants").select("id").eq("id", item.restaurant_id).eq("owner_byahe_id", claims.byahe_id).single();
    if (!rest) return json({ error: "Forbidden" }, 403);

    const { data: updated, error } = await supabase.from("menu_items").update({ is_available }).eq("id", menu_item_id).select().single();
    if (error) throw error;
    return json({ item: updated });
  } catch (e: any) {
    return json({ error: e.message }, e.message === "Missing token" ? 401 : 400);
  }
});
