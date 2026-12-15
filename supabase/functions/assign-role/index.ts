import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "jsr:@supabase/supabase-js@2";
import { handleCors } from "../_shared/cors.ts";
import { ok, err } from "../_shared/responses.ts";
import { requireAuth, checkPermission, logAudit, AuthError } from "../_shared/auth.ts";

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
    if (!await checkPermission(supabase, payload.roles, "manage_users")) return err("Forbidden", 403);

    const callerId = payload.sub;
    const body = await req.json().catch(() => ({}));
    const { user_id, role_name, application_id } = body;

    if (!user_id || !role_name) return err("user_id and role_name are required", 400);

    const { error: roleError } = await supabase
      .from("user_roles")
      .upsert({ user_id, role_name, assigned_by: callerId }, { onConflict: "user_id,role_name", ignoreDuplicates: true });

    if (roleError) return err(roleError.message, 500);

    if (application_id) {
      await supabase.from("partner_applications")
        .update({ status: "approved", reviewed_at: new Date().toISOString(), reviewed_by: callerId })
        .eq("id", application_id);
    }

    const [targetUserRes, targetProfileRes] = await Promise.all([
      supabase.from("users").select("byahe_id").eq("id", user_id).maybeSingle(),
      supabase.from("profiles").select("display_name").eq("user_id", user_id).maybeSingle(),
    ]);

    await logAudit(supabase, {
      actor_id: callerId, actor_byahe_id: payload.byahe_id, actor_name: payload.name,
      action: "role.assign", target_user_id: user_id,
      target_byahe_id: targetUserRes.data?.byahe_id || null,
      target_name: targetProfileRes.data?.display_name || null,
      details: { role_name },
    });

    return ok({ success: true, user_id, role_name });
  } catch (e) {
    if (e instanceof AuthError) return err(e.message, e.status);
    return err("Internal server error", 500, String(e));
  }
});
