// Gets a staff account ready for an authenticator app (TOTP) factor.
// Supabase Auth names a TOTP factor after the user's email, so a phone-only
// account cannot enroll ("AccountName must be set"). For active KYC reviewers
// (admin_manager, super_admin) with no email, this sets an internal,
// confirmed address <public id>@staff.byahe365.com. No mail is ever sent.
// POST with the user's access token. Role comes from core.profiles only.
import { createClient } from "npm:@supabase/supabase-js@2";
import { db } from "../_shared/db.ts";
import { corsHeaders, fail, json } from "../_shared/http.ts";

const reviewerRoles = new Set(["admin_manager", "super_admin"]);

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

  const { data: userData, error: userError } = await admin.auth.getUser(token);
  const user = userData?.user;
  if (userError || !user) return fail(401, "no_session", "Please sign in again.");

  try {
    const rows = await db()<{ role: string; status: string; public_id: string }[]>`
      select role::text, status::text, public_id from core.profiles where id = ${user.id}::uuid`;
    const p = rows[0];
    if (!p || p.status !== "active" || !reviewerRoles.has(p.role)) {
      return fail(403, "not_allowed", "Only identity reviewers can set up an authenticator.");
    }
    if (user.email) return json(200, { ready: true, changed: false });

    const email = `${p.public_id.toLowerCase()}@staff.byahe365.com`;
    const { error } = await admin.auth.admin.updateUserById(user.id, { email, email_confirm: true });
    if (error) throw error;
    await db()`insert into core.audit_log (actor_id, action, target_type, target_id, detail)
      values (${user.id}::uuid, 'staff_mfa_prepare', 'user', ${user.id}, ${db().json({ email })})`;
    return json(200, { ready: true, changed: true });
  } catch (e) {
    console.error(`staff-mfa-prepare failed for ${user.id}: ${(e as Error).message}`);
    return fail(500, "prepare_failed", "We could not set up the authenticator. Please try again.");
  }
});
