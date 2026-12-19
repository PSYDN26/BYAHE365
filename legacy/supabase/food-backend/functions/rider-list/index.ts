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

const ADMIN_ROLES = ["admin", "super_admin", "admin_manager", "admin_executive"];

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response(null, { status: 200, headers: corsHeaders });

  const json = (data: unknown, status = 200) =>
    new Response(JSON.stringify(data), { status, headers: { ...corsHeaders, "Content-Type": "application/json" } });

  try {
    const claims = await verifyToken(req);
    if (!claims.roles.some((r) => ADMIN_ROLES.includes(r))) return json({ error: "Forbidden" }, 403);

    const url = new URL(req.url);
    const cityPsgc = url.searchParams.get("city_psgc");
    const status = url.searchParams.get("status");
    const limit = parseInt(url.searchParams.get("limit") ?? "50");
    const offset = parseInt(url.searchParams.get("offset") ?? "0");

    let query = supabase
      .from("riders")
      .select("*", { count: "exact" })
      .range(offset, offset + limit - 1)
      .order("status")
      .order("rating", { ascending: false });

    if (cityPsgc) query = query.eq("city_psgc", cityPsgc);
    if (status) query = query.eq("status", status);

    const { data: riders, count } = await query;
    return json({ riders: riders ?? [], total_count: count ?? 0 });
  } catch (e: any) {
    return json({ error: e.message }, e.message === "Missing token" ? 401 : 400);
  }
});
