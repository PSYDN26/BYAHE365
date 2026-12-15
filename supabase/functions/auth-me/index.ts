import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "jsr:@supabase/supabase-js@2";
import { handleCors } from "../_shared/cors.ts";
import { ok, err } from "../_shared/responses.ts";
import { requireAuth, AuthError } from "../_shared/auth.ts";

Deno.serve(async (req: Request) => {
  const corsResponse = handleCors(req);
  if (corsResponse) return corsResponse;

  if (req.method !== "GET") return err("Method not allowed", 405);

  try {
    const supabaseUrl = Deno.env.get("SUPABASE_URL")!;
    const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
    const jwtSecret = Deno.env.get("BYAHE_JWT_SECRET") || serviceRoleKey;
    const supabase = createClient(supabaseUrl, serviceRoleKey);

    const payload = await requireAuth(req, supabase, jwtSecret);

    const { data: user } = await supabase
      .from("users")
      .select("id, byahe_id, email, phone, status")
      .eq("id", payload.sub)
      .single();

    if (!user || user.status === "suspended") {
      return err("User not found or suspended", 401);
    }

    const [profileRes, rolesRes, orgsRes] = await Promise.all([
      supabase.from("profiles").select("display_name, avatar_url, kyc_status").eq("user_id", user.id).maybeSingle(),
      supabase.from("user_roles").select("role_name").eq("user_id", user.id),
      supabase.from("organization_members").select("org_id, role_within_org, organizations(name, type)").eq("user_id", user.id),
    ]);

    return ok({
      id: user.id,
      byahe_id: user.byahe_id,
      email: user.email,
      phone: user.phone,
      display_name: profileRes.data?.display_name || "",
      avatar_url: profileRes.data?.avatar_url || null,
      kyc_status: profileRes.data?.kyc_status || "none",
      roles: (rolesRes.data || []).map((r) => r.role_name),
      organizations: orgsRes.data || [],
    });
  } catch (e) {
    if (e instanceof AuthError) return err(e.message, e.status);
    return err("Internal server error", 500, String(e));
  }
});
