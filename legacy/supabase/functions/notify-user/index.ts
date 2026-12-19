import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "jsr:@supabase/supabase-js@2";
import { handleCors } from "../_shared/cors.ts";
import { ok, err } from "../_shared/responses.ts";

// Internal endpoint — called by other edge functions using the service role key.
// Not called by the browser directly.
Deno.serve(async (req: Request) => {
  const corsResponse = handleCors(req);
  if (corsResponse) return corsResponse;

  try {
    const supabaseUrl = Deno.env.get("SUPABASE_URL")!;
    const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;

    // Callers must pass the service role key as Bearer token
    const auth = req.headers.get("Authorization") || "";
    const token = auth.replace("Bearer ", "").trim();
    if (token !== serviceRoleKey) return err("Forbidden", 403);

    const supabase = createClient(supabaseUrl, serviceRoleKey);

    const body = await req.json().catch(() => ({}));
    const { user_id, title, body: notifBody, type, ref_id, ref_type } =
      body as {
        user_id: string;
        title: string;
        body: string;
        type?: string;
        ref_id?: string;
        ref_type?: string;
      };

    if (!user_id || !title || !notifBody) {
      return err("user_id, title, and body are required", 400);
    }

    const { data, error } = await supabase
      .from("notifications")
      .insert({
        user_id,
        title,
        body: notifBody,
        type: type || "system",
        ref_id: ref_id || null,
        ref_type: ref_type || null,
      })
      .select()
      .single();

    if (error) return err(error.message, 500);

    return ok({ success: true, notification: data }, 201);
  } catch (e) {
    return err("Internal server error", 500, String(e));
  }
});
