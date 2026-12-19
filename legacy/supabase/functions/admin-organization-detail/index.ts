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
      const org_id = url.searchParams.get("org_id");
      if (!org_id) return err("org_id is required", 400);

      const { data: org, error: orgErr } = await supabase
        .from("organizations").select("id, name, type, region, created_at, updated_at").eq("id", org_id).single();
      if (orgErr || !org) return err("Organization not found", 404);

      const { data: rawMembers } = await supabase
        .from("organization_members").select("user_id, role_within_org, joined_at").eq("org_id", org_id).order("joined_at", { ascending: true });

      const userIds = (rawMembers || []).map((m: { user_id: string }) => m.user_id);
      let userMap: Record<string, { byahe_id: string; email: string }> = {};
      let profileMap: Record<string, string> = {};

      if (userIds.length > 0) {
        const [usersRes, profilesRes] = await Promise.all([
          supabase.from("users").select("id, byahe_id, email").in("id", userIds),
          supabase.from("profiles").select("user_id, display_name").in("user_id", userIds),
        ]);
        for (const u of usersRes.data || []) userMap[u.id] = { byahe_id: u.byahe_id, email: u.email };
        for (const p of profilesRes.data || []) profileMap[p.user_id] = p.display_name;
      }

      const members = (rawMembers || []).map((m: { user_id: string; role_within_org: string; joined_at: string }) => ({
        user_id: m.user_id, byahe_id: userMap[m.user_id]?.byahe_id || null,
        email: userMap[m.user_id]?.email || null, display_name: profileMap[m.user_id] || null,
        role_within_org: m.role_within_org, joined_at: m.joined_at,
      }));

      return ok({ org, members });
    }

    if (req.method === "PATCH") {
      if (!await checkPermission(supabase, payload.roles, "manage_organizations")) return err("Forbidden", 403);

      const body = await req.json().catch(() => ({}));
      const { org_id, name, type, region } = body;
      if (!org_id) return err("org_id is required", 400);

      const updates: Record<string, unknown> = { updated_at: new Date().toISOString() };
      if (name?.trim()) updates.name = name.trim();
      if (type && VALID_TYPES.includes(type)) updates.type = type;
      if (region !== undefined) updates.region = region?.trim() || null;

      const { data: org, error } = await supabase
        .from("organizations").update(updates).eq("id", org_id).select("id, name, type, region, created_at, updated_at").single();
      if (error) throw error;

      await logAudit(supabase, {
        actor_id: callerId, actor_byahe_id: payload.byahe_id, actor_name: payload.name,
        action: "org.update", details: { org_id: org.id, org_name: org.name, changes: updates },
      });

      return ok({ org });
    }

    if (req.method === "DELETE") {
      if (!await checkPermission(supabase, payload.roles, "manage_organizations")) return err("Forbidden", 403);

      const body = await req.json().catch(() => ({}));
      const { org_id } = body;
      if (!org_id) return err("org_id is required", 400);

      const { data: org } = await supabase.from("organizations").select("name, type").eq("id", org_id).single();
      if (!org) return err("Organization not found", 404);

      await supabase.from("organizations").delete().eq("id", org_id);

      await logAudit(supabase, {
        actor_id: callerId, actor_byahe_id: payload.byahe_id, actor_name: payload.name,
        action: "org.delete", details: { org_id, org_name: org.name, type: org.type },
      });

      return ok({ success: true });
    }

    return err("Method not allowed", 405);
  } catch (e) {
    if (e instanceof AuthError) return err(e.message, e.status);
    return err("Internal server error", 500, String(e));
  }
});
