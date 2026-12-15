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

    const body = await req.json().catch(() => ({}));
    // id = specific notification ID, or "all" to mark everything read
    const { id } = body as { id?: string };

    const now = new Date().toISOString();

    if (id === "all" || !id) {
      const { error } = await supabase
        .from("notifications")
        .update({ read_at: now })
        .eq("user_id", userId)
        .is("read_at", null);
      if (error) return err(error.message, 500);
      return ok({ success: true, marked: "all" });
    }

    // Mark single notification read, verify ownership
    const { data: notif } = await supabase
      .from("notifications")
      .select("id, user_id")
      .eq("id", id)
      .maybeSingle();

    if (!notif) return err("Notification not found", 404);
    if (notif.user_id !== userId) return err("Forbidden", 403);

    const { error } = await supabase
      .from("notifications")
      .update({ read_at: now })
      .eq("id", id);
    if (error) return err(error.message, 500);

    return ok({ success: true, marked: id });
  } catch (e) {
    if (e instanceof AuthError) return err(e.message, e.status);
    return err("Internal server error", 500, String(e));
  }
});
