import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "jsr:@supabase/supabase-js@2";
import { handleCors } from "../_shared/cors.ts";
import { ok, err } from "../_shared/responses.ts";
import { requireAuth, checkPermission, AuthError } from "../_shared/auth.ts";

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
    if (!await checkPermission(supabase, payload.roles, "view_reports")) return err("Forbidden", 403);

    const weekAgo = new Date(Date.now() - 7 * 24 * 60 * 60 * 1000).toISOString();

    const [usersRes, pendingRes, partnersRes, weekRes] = await Promise.all([
      supabase.from("users").select("id", { count: "exact", head: true }),
      supabase.from("partner_applications").select("id", { count: "exact", head: true }).eq("status", "pending"),
      supabase.from("partner_applications").select("id", { count: "exact", head: true }).eq("status", "approved"),
      supabase.from("partner_applications").select("id", { count: "exact", head: true }).gte("submitted_at", weekAgo),
    ]);

    return ok({
      total_users: usersRes.count ?? 0,
      pending_applications: pendingRes.count ?? 0,
      active_partners: partnersRes.count ?? 0,
      applications_this_week: weekRes.count ?? 0,
    });
  } catch (e) {
    if (e instanceof AuthError) return err(e.message, e.status);
    return err("Internal server error", 500, String(e));
  }
});
