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
    const q = url.searchParams.get("q") ?? "";
    const category = url.searchParams.get("category") ?? "";
    const city_psgc = url.searchParams.get("city_psgc") ?? "";
    const page = parseInt(url.searchParams.get("page") ?? "1");
    const limit = 20;
    const offset = (page - 1) * limit;

    let query = supabase.from("restaurants").select("*", { count: "exact" }).eq("status", "active");
    if (q) query = query.ilike("name", `%${q}%`);
    if (category) query = query.eq("category", category);
    if (city_psgc) query = query.eq("city_psgc", city_psgc);
    query = query.order("name").range(offset, offset + limit - 1);

    const { data, count, error } = await query;
    if (error) throw error;

    // Compute is_open for each restaurant using PH time (UTC+8)
    const nowPH = new Date(new Date().toLocaleString("en-US", { timeZone: "Asia/Manila" }));
    const dayKey = ["sun","mon","tue","wed","thu","fri","sat"][nowPH.getDay()];
    const curMin = nowPH.getHours() * 60 + nowPH.getMinutes();

    const restaurants = (data ?? []).map((r) => {
      const slot = r.operating_hours?.[dayKey];
      let is_open = false;
      if (slot) {
        const [oh, om] = slot.open.split(":").map(Number);
        const [ch, cm] = slot.close.split(":").map(Number);
        is_open = curMin >= oh * 60 + om && curMin < ch * 60 + cm;
      }
      return { ...r, is_open };
    });

    return json({ restaurants, total: count ?? 0 });
  } catch (e: any) {
    return json({ error: e.message }, e.message === "Missing token" ? 401 : 400);
  }
});
