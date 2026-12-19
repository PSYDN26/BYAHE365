import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "jsr:@supabase/supabase-js@2";
import { handleCors } from "../_shared/cors.ts";
import { ok, err } from "../_shared/responses.ts";
import { requireAuth, checkPermission, logAudit, AuthError } from "../_shared/auth.ts";

Deno.serve(async (req: Request) => {
  const corsResponse = handleCors(req);
  if (corsResponse) return corsResponse;

  try {
    const supabaseUrl = Deno.env.get("SUPABASE_URL")!;
    const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
    const jwtSecret = Deno.env.get("BYAHE_JWT_SECRET") || serviceRoleKey;
    const supabase = createClient(supabaseUrl, serviceRoleKey);

    const payload = await requireAuth(req, supabase, jwtSecret);
    const callerId = payload.sub;

    if (!await checkPermission(supabase, payload.roles, "manage_organizations")) return err("Forbidden", 403);

    const body = await req.json().catch(() => ({}));

    if (req.method === "POST") {
      const { org_id, user_id, role_within_org } = body;
      if (!org_id || !user_id) return err("org_id and user_id are required", 400);

      const [orgRes, userRes] = await Promise.all([
        supabase.from("organizations").select("id, name").eq("id", org_id).maybeSingle(),
        supabase.from("users").select("id, byahe_id").eq("id", user_id).maybeSingle(),
      ]);

      if (!orgRes.data) return err("Organization not found", 404);
      if (!userRes.data) return err("User not found", 404);

      const { data: member, error } = await supabase
        .from("organization_members")
        .insert({ org_id, user_id, role_within_org: role_within_org?.trim() || "member" })
        .select("user_id, role_within_org, joined_at")
        .single();

      if (error) {
        if (error.code === "23505") return err("User is already a member of this organization", 409);
        throw error;
      }

      const { data: profile } = await supabase.from("profiles").select("display_name").eq("user_id", user_id).maybeSingle();

      await logAudit(supabase, {
        actor_id: callerId, actor_byahe_id: payload.byahe_id, actor_name: payload.name,
        action: "org.member_add", target_user_id: user_id, target_byahe_id: userRes.data.byahe_id,
        target_name: profile?.display_name || null,
        details: { org_id, org_name: orgRes.data.name, role_within_org: member.role_within_org },
      });

      return ok({ success: true, member }, 201);
    }

    if (req.method === "DELETE") {
      const { org_id, user_id } = body;
      if (!org_id || !user_id) return err("org_id and user_id are required", 400);

      const [orgRes, userRes, profileRes] = await Promise.all([
        supabase.from("organizations").select("name").eq("id", org_id).maybeSingle(),
        supabase.from("users").select("byahe_id").eq("id", user_id).maybeSingle(),
        supabase.from("profiles").select("display_name").eq("user_id", user_id).maybeSingle(),
      ]);

      await supabase.from("organization_members").delete().match({ org_id, user_id });

      await logAudit(supabase, {
        actor_id: callerId, actor_byahe_id: payload.byahe_id, actor_name: payload.name,
        action: "org.member_remove", target_user_id: user_id,
        target_byahe_id: userRes.data?.byahe_id || null, target_name: profileRes.data?.display_name || null,
        details: { org_id, org_name: orgRes.data?.name || null },
      });

      return ok({ success: true });
    }

    return err("Method not allowed", 405);
  } catch (e) {
    if (e instanceof AuthError) return err(e.message, e.status);
    return err("Internal server error", 500, String(e));
  }
});
