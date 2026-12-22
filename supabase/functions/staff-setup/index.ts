// POST /staff-setup { email, code, password } — first sign-in of a staff
// member (or a password reset by a super admin's new code). The code comes
// from core.create_staff_invite (shown once to a super admin, or to the
// project owner in the SQL editor for the first super admin). No email is
// sent. The person chooses their own password here; the account is created
// if it does not exist yet. 5 wrong tries lock a code.
import { createClient } from "npm:@supabase/supabase-js@2";
import { db } from "../_shared/db.ts";
import { corsHeaders, fail, json } from "../_shared/http.ts";
import { parseSetup, SETUP_MESSAGES } from "../_shared/staff_setup.ts";

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return fail(405, "method_not_allowed", "Use POST.");

  let raw: unknown;
  try {
    raw = await req.json();
  } catch {
    return fail(400, "bad_request", SETUP_MESSAGES.bad_request);
  }
  const input = parseSetup(raw);
  if (typeof input === "string") return fail(400, input, SETUP_MESSAGES[input]);

  try {
    const [check] = await db()<{ invite_id: string | null; role: string | null; reason: string | null }[]>`
      select invite_id, role::text, reason from core.check_staff_invite(${input.email}, ${input.code})`;
    if (!check?.invite_id) {
      const reason = check?.reason ?? "no_invite";
      return fail(reason === "too_many_tries" ? 429 : 403, reason, SETUP_MESSAGES[reason]);
    }

    const admin = createClient(
      Deno.env.get("SUPABASE_URL")!,
      Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
      { auth: { persistSession: false, autoRefreshToken: false } },
    );
    const [found] = await db()<{ id: string | null }[]>`select core.auth_user_by_email(${input.email}) as id`;
    let userId = found?.id ?? null;
    if (userId) {
      // Role first, so a rider/merchant email is refused before any change.
      await db()`select core.finish_staff_invite(${check.invite_id}::uuid, ${userId}::uuid)`;
      const { error } = await admin.auth.admin.updateUserById(userId, {
        password: input.password,
        email_confirm: true,
        user_metadata: { pw_changed: true },
      });
      if (error) throw error;
    } else {
      const { data, error } = await admin.auth.admin.createUser({
        email: input.email,
        password: input.password,
        email_confirm: true,
        user_metadata: { pw_changed: true },
      });
      if (error || !data.user) throw error ?? new Error("no user");
      userId = data.user.id;
      await db()`select core.finish_staff_invite(${check.invite_id}::uuid, ${userId}::uuid)`;
    }
    return json(200, { ok: true, role: check.role });
  } catch (e) {
    const message = (e as Error).message ?? "";
    if (message.includes("partner_roles_in_use")) {
      return fail(409, "partner_roles_in_use", SETUP_MESSAGES.partner_roles_in_use);
    }
    console.error(`staff-setup failed: ${message}`);
    return fail(500, "server_error", "We could not finish the set-up. Please try again.");
  }
});
