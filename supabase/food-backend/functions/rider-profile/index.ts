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
  return payload as { sub: string; byahe_id: string; name?: string; roles: string[] };
}

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response(null, { status: 200, headers: corsHeaders });

  const json = (data: unknown, status = 200) =>
    new Response(JSON.stringify(data), { status, headers: { ...corsHeaders, "Content-Type": "application/json" } });

  try {
    const claims = await verifyToken(req);

    const { data: rider } = await supabase
      .from("riders")
      .select("*")
      .eq("byahe_id", claims.byahe_id)
      .maybeSingle();

    if (rider) return json({ rider });

    // Auto-provision: trust JWT role claim (signed by Gateway Core)
    if (!claims.roles.includes("delivery_rider")) {
      return json({ error: "Rider profile not found" }, 404);
    }

    const now = new Date().toISOString();
    const { data: newRider, error: upsertErr } = await supabase
      .from("riders")
      .upsert({
        byahe_id: claims.byahe_id,
        display_name: (claims as any).name || claims.byahe_id,
        phone: "",
        city_psgc: "",
        status: "offline",
        updated_at: now,
      }, { onConflict: "byahe_id", ignoreDuplicates: false })
      .select("*")
      .single();

    if (upsertErr || !newRider) return json({ error: "Failed to provision rider profile" }, 500);
    return json({ rider: newRider });
  } catch (e: any) {
    return json({ error: e.message }, e.message === "Missing token" ? 401 : 400);
  }
});
