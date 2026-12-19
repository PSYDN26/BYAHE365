// Deletes the signed-in user's account (Apple 5.1.1(v), Google Play policy).
// POST with the user's access token. Clears personal data in core.profiles,
// writes the audit log, then removes the auth user.
import { createClient } from "npm:@supabase/supabase-js@2";
import { db } from "../_shared/db.ts";
import { corsHeaders, fail, json } from "../_shared/http.ts";

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return fail(405, "method_not_allowed", "Use POST.");

  const token = req.headers.get("Authorization")?.replace(/^Bearer\s+/i, "");
  if (!token) return fail(401, "no_session", "Please sign in again.");

  const admin = createClient(
    Deno.env.get("SUPABASE_URL")!,
    Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
    { auth: { persistSession: false, autoRefreshToken: false } },
  );

  // Who is calling? Trust only the verified token, never a body field.
  const { data: userData, error: userError } = await admin.auth.getUser(token);
  const userId = userData?.user?.id;
  if (userError || !userId) return fail(401, "no_session", "Please sign in again.");

  try {
    // Open orders block deletion; checked here when food.orders exists (Phase 3).
    await db()`select core.delete_account(${userId}::uuid)`;
    const { error } = await admin.auth.admin.deleteUser(userId);
    if (error) throw error;
    return json(200, { deleted: true });
  } catch (e) {
    console.error(`account-delete failed for ${userId}: ${(e as Error).message}`);
    return fail(500, "delete_failed", "We could not delete the account. Please try again or contact support.");
  }
});
