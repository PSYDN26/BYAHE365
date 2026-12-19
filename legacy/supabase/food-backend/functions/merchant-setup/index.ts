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

function slugify(text: string): string {
  return text.toLowerCase().replace(/[^a-z0-9]+/g, "-").replace(/^-|-$/g, "");
}

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response(null, { status: 200, headers: corsHeaders });
  const json = (data: unknown, status = 200) => new Response(JSON.stringify(data), { status, headers: { ...corsHeaders, "Content-Type": "application/json" } });

  try {
    const claims = await verifyToken(req);
    if (!claims.roles.includes("merchant")) return json({ error: "Forbidden" }, 403);

    const body = await req.json();
    const { name, description, category,
            region_psgc, province_psgc, city_psgc, barangay_psgc,
            street_address, latitude, longitude,
            cover_url, logo_url, operating_hours, status } = body;
    if (!name) return json({ error: "name is required" }, 400);
    if (!region_psgc || !province_psgc || !city_psgc || !barangay_psgc || !street_address) {
      return json({ error: "Full PSGC address is required (region, province, city, barangay, street_address)" }, 400);
    }

    // Check if merchant already has a restaurant
    const { data: existing } = await supabase.from("restaurants").select("id, slug").eq("owner_byahe_id", claims.byahe_id).single();

    const updates = {
      owner_byahe_id: claims.byahe_id,
      name,
      description: description ?? "",
      category: category ?? "other",
      region_psgc:    region_psgc,
      province_psgc:  province_psgc,
      city_psgc:      city_psgc,
      barangay_psgc:  barangay_psgc,
      street_address: street_address,
      latitude:       Number(latitude) || 0,
      longitude:      Number(longitude) || 0,
      cover_url: cover_url ?? null,
      logo_url: logo_url ?? null,
      operating_hours: operating_hours ?? {},
      status: status ?? "inactive",
    };

    let restaurant;
    if (existing) {
      const { data, error } = await supabase.from("restaurants").update(updates).eq("id", existing.id).select().single();
      if (error) throw error;
      restaurant = data;
    } else {
      // Generate unique slug
      const base = slugify(name);
      let slug = base;
      let n = 1;
      while (true) {
        const { data: taken } = await supabase.from("restaurants").select("id").eq("slug", slug).single();
        if (!taken) break;
        slug = `${base}-${n++}`;
      }
      const { data, error } = await supabase.from("restaurants").insert({ ...updates, slug }).select().single();
      if (error) throw error;
      restaurant = data;
    }

    return json({ restaurant });
  } catch (e: any) {
    return json({ error: e.message }, e.message === "Missing token" ? 401 : 400);
  }
});
