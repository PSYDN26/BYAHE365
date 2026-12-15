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
    if (!await checkPermission(supabase, payload.roles, "view_applications")) return err("Forbidden", 403);

    const url = new URL(req.url);
    const status = url.searchParams.get("status") || "all";
    const page = parseInt(url.searchParams.get("page") || "1", 10);
    const limit = Math.min(parseInt(url.searchParams.get("limit") || "20", 10), 100);
    const offset = (page - 1) * limit;

    let query = supabase.from("partner_applications")
      .select("id, role_name, status, form_data, submitted_at, reviewed_at, reviewer_note, user_id", { count: "exact" })
      .order("submitted_at", { ascending: false })
      .range(offset, offset + limit - 1);

    if (status !== "all") query = query.eq("status", status);

    const { data: apps, count, error } = await query;
    if (error) return err(error.message, 500);
    if (!apps || apps.length === 0) return ok({ applications: [], total: count ?? 0 });

    const userIds = [...new Set(apps.map((a: { user_id: string }) => a.user_id))];

    const [usersRes, profilesRes] = await Promise.all([
      supabase.from("users").select("id, byahe_id, email").in("id", userIds),
      supabase.from("profiles").select("user_id, display_name, kyc_status").in("user_id", userIds),
    ]);

    // deno-lint-ignore no-explicit-any
    const userMap = Object.fromEntries((usersRes.data || []).map((u: any) => [u.id, u]));
    // deno-lint-ignore no-explicit-any
    const profileMap = Object.fromEntries((profilesRes.data || []).map((p: any) => [p.user_id, p]));

    // deno-lint-ignore no-explicit-any
    const applications = apps.map((app: any) => ({
      id: app.id, role_name: app.role_name, status: app.status,
      form_data: app.form_data, submitted_at: app.submitted_at,
      reviewed_at: app.reviewed_at, reviewer_note: app.reviewer_note,
      user: {
        id: app.user_id,
        byahe_id: (userMap[app.user_id] as any)?.byahe_id || "",
        email: (userMap[app.user_id] as any)?.email || "",
        display_name: (profileMap[app.user_id] as any)?.display_name || "",
      },
    }));

    return ok({ applications, total: count ?? 0 });
  } catch (e) {
    if (e instanceof AuthError) return err(e.message, e.status);
    return err("Internal server error", 500, String(e));
  }
});
