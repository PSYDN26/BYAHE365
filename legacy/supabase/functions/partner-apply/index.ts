import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "jsr:@supabase/supabase-js@2";
import { handleCors } from "../_shared/cors.ts";
import { ok, err } from "../_shared/responses.ts";
import { requireAuth, AuthError } from "../_shared/auth.ts";

Deno.serve(async (req: Request) => {
  const corsResponse = handleCors(req);
  if (corsResponse) return corsResponse;

  try {
    const supabaseUrl = Deno.env.get("SUPABASE_URL")!;
    const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
    const jwtSecret = Deno.env.get("BYAHE_JWT_SECRET") || serviceRoleKey;
    const supabase = createClient(supabaseUrl, serviceRoleKey);

    const payload = await requireAuth(req, supabase, jwtSecret);
    const userId = payload.sub;

    if (req.method === "GET") {
      const { data, error } = await supabase
        .from("partner_applications")
        .select("id, role_name, status, form_data, submitted_at, reviewed_at, reviewer_note")
        .eq("user_id", userId)
        .order("submitted_at", { ascending: false });

      if (error) return err(error.message, 500);
      return ok({ applications: data });
    }

    if (req.method === "POST") {
      const body = await req.json().catch(() => ({}));
      const { role_name, form_data } = body;
      if (!role_name || !form_data) return err("role_name and form_data are required", 400);

      const { data: profile } = await supabase
        .from("profiles")
        .select("kyc_status")
        .eq("user_id", userId)
        .maybeSingle();
      if (!profile || profile.kyc_status !== "verified") {
        return err("Identity verification is required before applying as a partner", 403);
      }

      const { data: existingRole } = await supabase
        .from("user_roles").select("role_name")
        .eq("user_id", userId).eq("role_name", role_name).maybeSingle();
      if (existingRole) return err("You already have this role", 409);

      const { data: pending } = await supabase
        .from("partner_applications").select("id, role_name, submitted_at")
        .eq("user_id", userId).eq("status", "pending").maybeSingle();
      if (pending) return err("You already have a pending application", 409);

      // Validate PSGC fields are present for address-bearing roles
      const PSGC_REQUIRED: Record<string, string[]> = {
        merchant:          ["region_psgc", "province_psgc", "city_psgc", "barangay_psgc", "street_address"],
        errand_runner:     ["region_psgc", "province_psgc", "city_psgc", "barangay_psgc"],
        activity_provider: ["region_psgc", "province_psgc", "city_psgc"],
      };
      const requiredPsgc = PSGC_REQUIRED[role_name];
      if (requiredPsgc) {
        const missing = requiredPsgc.filter((f: string) => !form_data[f]);
        if (missing.length > 0) {
          return err(`Missing required address fields: ${missing.join(", ")}`, 400);
        }
      }

      const { data: inserted, error: insertError } = await supabase
        .from("partner_applications")
        .insert({ user_id: userId, role_name, form_data })
        .select().single();
      if (insertError) return err(insertError.message, 500);

      return ok({ success: true, application: inserted }, 201);
    }

    return err("Method not allowed", 405);
  } catch (e) {
    if (e instanceof AuthError) return err(e.message, e.status);
    return err("Internal server error", 500, String(e));
  }
});
