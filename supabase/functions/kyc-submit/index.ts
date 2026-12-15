import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "jsr:@supabase/supabase-js@2";
import { handleCors } from "../_shared/cors.ts";
import { ok, err } from "../_shared/responses.ts";
import { requireAuth, AuthError } from "../_shared/auth.ts";

Deno.serve(async (req: Request) => {
  const corsResponse = handleCors(req);
  if (corsResponse) return corsResponse;
  if (req.method !== "POST") return err("Method not allowed", 405);

  try {
    const supabaseUrl = Deno.env.get("SUPABASE_URL")!;
    const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
    const jwtSecret = Deno.env.get("BYAHE_JWT_SECRET") || serviceRoleKey;
    const supabase = createClient(supabaseUrl, serviceRoleKey);

    const payload = await requireAuth(req, supabase, jwtSecret);
    const userId = payload.sub;

    const body = await req.json().catch(() => ({}));
    const { full_name, birthdate, id_type, id_number, address, municipality,
            region_psgc, province_psgc, city_psgc, barangay_psgc,
            id_image_path } = body;

    if (!full_name || !birthdate || !id_type || !id_number || !address) {
      return err("Required fields: full_name, birthdate, id_type, id_number, address", 400);
    }
    if (!id_image_path) return err("A photo of your valid ID is required", 400);

    const { data: profile } = await supabase
      .from("profiles").select("kyc_status").eq("user_id", userId).maybeSingle();

    if (profile?.kyc_status === "verified") return err("Identity already verified", 409);

    const { error: updateError } = await supabase.from("profiles").update({
      kyc_data: {
        full_name, birthdate, id_type, id_number, address, municipality,
        region_psgc:   region_psgc   ?? null,
        province_psgc: province_psgc ?? null,
        city_psgc:     city_psgc     ?? null,
        barangay_psgc: barangay_psgc ?? null,
        id_image_path,
      },
      kyc_status: "pending",
      kyc_submitted_at: new Date().toISOString(),
      updated_at: new Date().toISOString(),
    }).eq("user_id", userId);

    if (updateError) return err(updateError.message, 500);

    return ok({ success: true, kyc_status: "pending" });
  } catch (e) {
    if (e instanceof AuthError) return err(e.message, e.status);
    return err("Internal server error", 500, String(e));
  }
});
