import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "jsr:@supabase/supabase-js@2";
import { handleCors } from "../_shared/cors.ts";
import { ok, err } from "../_shared/responses.ts";
import { requireAuth, checkPermission, logAudit, AuthError } from "../_shared/auth.ts";

const VALID_TYPES = ["lgu", "business", "internal"];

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

    if (req.method === "GET") {
      if (!await checkPermission(supabase, payload.roles, "view_organizations")) return err("Forbidden", 403);

      const url = new URL(req.url);
      const search = url.searchParams.get("search") || "";
      const typeFilter = url.searchParams.get("type") || "";
      const page = Math.max(1, parseInt(url.searchParams.get("page") || "1", 10));
      const limit = Math.min(100, parseInt(url.searchParams.get("limit") || "20", 10));
      const offset = (page - 1) * limit;

      let query = supabase.from("organizations")
        .select("id, name, type, region, created_at, updated_at", { count: "exact" })
        .order("created_at", { ascending: false })
        .range(offset, offset + limit - 1);

      if (typeFilter && VALID_TYPES.includes(typeFilter)) query = query.eq("type", typeFilter);
      if (search) query = query.ilike("name", `%${search}%`);

      const { data: orgs, count, error } = await query;
      if (error) throw error;

      let memberCounts: Record<string, number> = {};
      if (orgs && orgs.length > 0) {
        const { data: members } = await supabase.from("organization_members").select("org_id").in("org_id", orgs.map((o: { id: string }) => o.id));
        for (const m of members || []) memberCounts[m.org_id] = (memberCounts[m.org_id] || 0) + 1;
      }

      const result = (orgs || []).map((o: Record<string, unknown>) => ({ ...o, member_count: memberCounts[o.id as string] || 0 }));
      return ok({ orgs: result, total: count ?? 0 });
    }

    if (req.method === "POST") {
      if (!await checkPermission(supabase, payload.roles, "manage_organizations")) return err("Forbidden", 403);

      const body = await req.json().catch(() => ({}));
      const { name, type, region } = body;
      if (!name?.trim() || !type || !VALID_TYPES.includes(type)) return err("name and valid type (lgu|business|internal) are required", 400);

      const { data: org, error } = await supabase
        .from("organizations").insert({ name: name.trim(), type, region: region?.trim() || null })
        .select("id, name, type, region, created_at, updated_at").single();
      if (error) throw error;

      await logAudit(supabase, {
        actor_id: callerId, actor_byahe_id: payload.byahe_id, actor_name: payload.name,
        action: "org.create", details: { org_id: org.id, org_name: org.name, type: org.type, region: org.region },
      });

      return ok({ org: { ...org, member_count: 0 } }, 201);
    }

    return err("Method not allowed", 405);
  } catch (e) {
    if (e instanceof AuthError) return err(e.message, e.status);
    return err("Internal server error", 500, String(e));
  }
});
