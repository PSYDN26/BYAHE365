import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "jsr:@supabase/supabase-js@2";
import { handleCors } from "../_shared/cors.ts";
import { ok, err } from "../_shared/responses.ts";
import { requireAuth, AuthError } from "../_shared/auth.ts";

Deno.serve(async (req: Request) => {
  const corsResponse = handleCors(req);
  if (corsResponse) return corsResponse;

  try {
    const supabaseUrl = Deno.env.get("SUPABASE_URL")!;
    const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
    const jwtSecret = Deno.env.get("BYAHE_JWT_SECRET") || serviceRoleKey;
    const supabase = createClient(supabaseUrl, serviceRoleKey);

    const payload = await requireAuth(req, supabase, jwtSecret);
    const userId = payload.sub;

    const url = new URL(req.url);
    const limit = Math.min(parseInt(url.searchParams.get("limit") || "30"), 50);
    const offset = parseInt(url.searchParams.get("offset") || "0");
    const unreadOnly = url.searchParams.get("unread") === "true";

    let query = supabase
      .from("notifications")
      .select("id, title, body, type, read_at, ref_id, ref_type, created_at", { count: "exact" })
      .eq("user_id", userId)
      .order("created_at", { ascending: false })
      .range(offset, offset + limit - 1);

    if (unreadOnly) query = query.is("read_at", null);

    const { data, error, count } = await query;
    if (error) return err(error.message, 500);

    const { count: unreadCount } = await supabase
      .from("notifications")
      .select("id", { count: "exact", head: true })
      .eq("user_id", userId)
      .is("read_at", null);

    return ok({ notifications: data, total: count ?? 0, unread_count: unreadCount ?? 0 });
  } catch (e) {
    if (e instanceof AuthError) return err(e.message, e.status);
    return err("Internal server error", 500, String(e));
  }
});
