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

    if (req.method === "GET") {
      if (!await checkPermission(supabase, payload.roles, "view_reports")) return err("Forbidden", 403);

      const [permsRes, rolePermsRes] = await Promise.all([
        supabase.from("permissions").select("id, name, description, created_at").order("created_at"),
        supabase.from("role_permissions").select("role_name, permission_name"),
      ]);

      const rolePermissions: Record<string, string[]> = {};
      for (const rp of rolePermsRes.data || []) {
        if (!rolePermissions[rp.role_name]) rolePermissions[rp.role_name] = [];
        rolePermissions[rp.role_name].push(rp.permission_name);
      }

      return ok({ permissions: permsRes.data || [], role_permissions: rolePermissions });
    }

    if (req.method === "POST") {
      if (!await checkPermission(supabase, payload.roles, "manage_permissions")) return err("Forbidden: requires manage_permissions", 403);

      const body = await req.json().catch(() => ({}));
      const { role_name, permission_name } = body;
      if (!role_name || !permission_name) return err("role_name and permission_name are required", 400);

      const { error } = await supabase.from("role_permissions")
        .upsert({ role_name, permission_name }, { onConflict: "role_name,permission_name", ignoreDuplicates: true });
      if (error) throw error;

      await logAudit(supabase, {
        actor_id: payload.sub, actor_byahe_id: payload.byahe_id, actor_name: payload.name,
        action: "permission.grant", details: { role_name, permission_name },
      });

      return ok({ success: true });
    }

    if (req.method === "DELETE") {
      if (!await checkPermission(supabase, payload.roles, "manage_permissions")) return err("Forbidden: requires manage_permissions", 403);

      const body = await req.json().catch(() => ({}));
      const { role_name, permission_name } = body;
      if (!role_name || !permission_name) return err("role_name and permission_name are required", 400);
      if (role_name === "super_admin") return err("Cannot revoke super_admin permissions — they are enforced in code", 422);

      await supabase.from("role_permissions").delete().match({ role_name, permission_name });

      await logAudit(supabase, {
        actor_id: payload.sub, actor_byahe_id: payload.byahe_id, actor_name: payload.name,
        action: "permission.revoke", details: { role_name, permission_name },
      });

      return ok({ success: true });
    }

    return err("Method not allowed", 405);
  } catch (e) {
    if (e instanceof AuthError) return err(e.message, e.status);
    return err("Internal server error", 500, String(e));
  }
});
