// Guard of the staging-only test tools: the project must be staging and the
// caller an active super admin (B365-088, B365-091).
import { createClient, type SupabaseClient } from "npm:@supabase/supabase-js@2";
import { db } from "./db.ts";
import { corsHeaders, fail } from "./http.ts";
import { isStaging } from "./wipe.ts";

export async function stagingAdmin(req: Request): Promise<Response | { admin: SupabaseClient; userId: string }> {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return fail(405, "method_not_allowed", "Use POST.");
  const url = Deno.env.get("SUPABASE_URL");
  if (!isStaging(url)) return fail(403, "not_staging", "This works on staging only.");

  const token = req.headers.get("Authorization")?.replace(/^Bearer\s+/i, "");
  if (!token) return fail(401, "no_session", "Please sign in again.");
  const admin = createClient(url!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, {
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const { data } = await admin.auth.getUser(token);
  const userId = data?.user?.id;
  if (!userId) return fail(401, "no_session", "Please sign in again.");
  const [p] = await db()<{ role: string; status: string }[]>`
    select role::text, status::text from core.profiles where id = ${userId}::uuid`;
  if (p?.role !== "super_admin" || p.status !== "active") return fail(403, "not_allowed", "Only the super admin can do this.");
  return { admin, userId };
}
