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
    if (!await checkPermission(supabase, payload.roles, "approve_applications")) return err("Forbidden", 403);

    const callerId = payload.sub;
    const body = await req.json().catch(() => ({}));
    const { application_id, action, reviewer_note } = body;
    if (!application_id || !action || !["approve", "reject"].includes(action)) return err("application_id and action ('approve'|'reject') are required", 400);

    const { data: app, error: appErr } = await supabase
      .from("partner_applications").select("id, user_id, role_name, status").eq("id", application_id).single();
    if (appErr || !app) return err("Application not found", 404);
    if (app.status !== "pending") return err(`Application is already ${app.status}`, 409);

    const now = new Date().toISOString();

    if (action === "approve") {
      await supabase.from("user_roles").upsert(
        { user_id: app.user_id, role_name: app.role_name, assigned_by: callerId },
        { onConflict: "user_id,role_name", ignoreDuplicates: true }
      );
      const { error: updateErr } = await supabase.from("partner_applications")
        .update({ status: "approved", reviewed_at: now, reviewed_by: callerId, reviewer_note: reviewer_note || null })
        .eq("id", application_id);
      if (updateErr) return err(updateErr.message, 500);
    } else {
      const { error: updateErr } = await supabase.from("partner_applications")
        .update({ status: "rejected", reviewed_at: now, reviewed_by: callerId, reviewer_note: reviewer_note || null })
        .eq("id", application_id);
      if (updateErr) return err(updateErr.message, 500);
    }

    const [targetUserRes, targetProfileRes] = await Promise.all([
      supabase.from("users").select("byahe_id").eq("id", app.user_id).maybeSingle(),
      supabase.from("profiles").select("display_name").eq("user_id", app.user_id).maybeSingle(),
    ]);

    await logAudit(supabase, {
      actor_id: callerId, actor_byahe_id: payload.byahe_id, actor_name: payload.name,
      action: `application.${action}`, target_user_id: app.user_id,
      target_byahe_id: targetUserRes.data?.byahe_id || null,
      target_name: targetProfileRes.data?.display_name || null,
      details: { role_name: app.role_name, reviewer_note: reviewer_note || null },
    });

    return ok({ success: true, action, application_id });
  } catch (e) {
    if (e instanceof AuthError) return err(e.message, e.status);
    return err("Internal server error", 500, String(e));
  }
});
