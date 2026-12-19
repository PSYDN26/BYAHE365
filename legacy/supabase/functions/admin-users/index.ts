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
    if (!await checkPermission(supabase, payload.roles, "view_users")) return err("Forbidden", 403);

    const url = new URL(req.url);
    const search = url.searchParams.get("search") || "";
    const page = parseInt(url.searchParams.get("page") || "1", 10);
    const limit = Math.min(parseInt(url.searchParams.get("limit") || "20", 10), 100);
    const offset = (page - 1) * limit;

    let query = supabase.from("users")
      .select("id, byahe_id, email, phone, status, created_at", { count: "exact" })
      .order("created_at", { ascending: false })
      .range(offset, offset + limit - 1);

    if (search) query = query.or(`email.ilike.%${search}%,byahe_id.ilike.%${search}%`);

    const { data: usersData, count, error } = await query;
    if (error) return err(error.message, 500);
    if (!usersData || usersData.length === 0) return ok({ users: [], total: count ?? 0 });

    const userIds = usersData.map((u: { id: string }) => u.id);

    const [profilesRes, rolesRes] = await Promise.all([
      supabase.from("profiles").select("user_id, display_name, kyc_status").in("user_id", userIds),
      supabase.from("user_roles").select("user_id, role_name").in("user_id", userIds),
    ]);

    const profileMap = Object.fromEntries((profilesRes.data || []).map((p: { user_id: string }) => [p.user_id, p]));
    const rolesMap: Record<string, string[]> = {};
    for (const r of rolesRes.data || []) {
      if (!rolesMap[r.user_id]) rolesMap[r.user_id] = [];
      rolesMap[r.user_id].push(r.role_name);
    }

    // deno-lint-ignore no-explicit-any
    const users = usersData.map((u: any) => ({
      id: u.id, byahe_id: u.byahe_id, email: u.email, phone: u.phone || "",
      status: u.status, created_at: u.created_at,
      display_name: (profileMap[u.id] as any)?.display_name || "",
      kyc_status: (profileMap[u.id] as any)?.kyc_status || "none",
      roles: rolesMap[u.id] || [],
    }));

    return ok({ users, total: count ?? 0 });
  } catch (e) {
    if (e instanceof AuthError) return err(e.message, e.status);
    return err("Internal server error", 500, String(e));
  }
});
