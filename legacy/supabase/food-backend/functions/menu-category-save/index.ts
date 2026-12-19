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

    const { restaurant_id, name, sort_order, id } = await req.json();
    if (!restaurant_id || !name) return json({ error: "restaurant_id and name are required" }, 400);

    // Verify ownership
    const { data: rest } = await supabase.from("restaurants").select("id").eq("id", restaurant_id).eq("owner_byahe_id", claims.byahe_id).single();
    if (!rest) return json({ error: "Forbidden" }, 403);

    let category;
    if (id) {
      const { data, error } = await supabase.from("menu_categories").update({ name, sort_order: sort_order ?? 0 }).eq("id", id).select().single();
      if (error) throw error;
      category = data;
    } else {
      const { data, error } = await supabase.from("menu_categories").insert({ restaurant_id, name, sort_order: sort_order ?? 0 }).select().single();
      if (error) throw error;
      category = data;
    }

    return json({ category });
  } catch (e: any) {
    return json({ error: e.message }, e.message === "Missing token" ? 401 : 400);
  }
});
