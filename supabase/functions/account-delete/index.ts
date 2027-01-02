// Closes the signed-in person's account, or only their rider or merchant role
// (Apple 5.1.1(v), Google Play policy; keep periods: D44).
// POST {scope: "account" | "delivery_rider" | "merchant", password}
//
// Day 0 locks it (core.request_deletion). The data-retention function and the
// daily SQL job erase it after 30 days. Until then the person can sign in and
// keep it (core.keep_account).
import { createClient } from "npm:@supabase/supabase-js@2";
import { db } from "../_shared/db.ts";
import { corsHeaders, fail, json } from "../_shared/http.ts";

const REFUSED: Record<string, [number, string]> = {
  open_orders: [409, "Finish or cancel your open orders first, then try again."],
  staff_account: [403, "Staff accounts are removed by the super admin."],
  only_role: [409, "This is your only account type. Choose Delete my whole account."],
  no_role: [409, "Your account does not have this role."],
  already_closed: [409, "This account is already deleted."],
  bad_scope: [400, "Choose what to delete."],
};

function refuse(code: string): Response {
  const [status, message] = REFUSED[code] ?? [500, "We could not delete the account. Please try again or contact support."];
  return fail(status, code, message);
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return fail(405, "method_not_allowed", "Use POST.");

  const token = req.headers.get("Authorization")?.replace(/^Bearer\s+/i, "");
  if (!token) return fail(401, "no_session", "Please sign in again.");
  const url = Deno.env.get("SUPABASE_URL")!;
  const options = { auth: { persistSession: false, autoRefreshToken: false } };
  const admin = createClient(url, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, options);

  // Who is calling? Trust only the verified token, never a body field.
  const { data: userData, error: userError } = await admin.auth.getUser(token);
  const user = userData?.user;
  if (userError || !user) return fail(401, "no_session", "Please sign in again.");

  const body = await req.json().catch(() => null) as { scope?: unknown; password?: unknown } | null;
  const scope = typeof body?.scope === "string" ? body.scope : "";
  const password = typeof body?.password === "string" ? body.password : "";
  if (!scope || !password) {
    return fail(400, "password_needed", "Update the app, then enter your password to delete your account.");
  }

  try {
    const sql = db();
    const [{ why }] = await sql`select core.deletion_block(${user.id}::uuid, ${scope}) as why`;
    if (why) return refuse(why);

    // An unlocked phone is not enough: ask for the password, 5 tries an hour.
    const [{ tries }] = await sql`select count(*)::int as tries from core.audit_log
      where actor_id = ${user.id}::uuid and action = 'account.delete_wrong_password' and at > now() - interval '1 hour'`;
    if (tries >= 5) return fail(429, "too_many_tries", "Too many tries. Please try again in an hour.");
    const check = createClient(url, Deno.env.get("SUPABASE_ANON_KEY")!, options);
    const { error: wrong } = await check.auth.signInWithPassword(
      user.phone ? { phone: `+${user.phone.replace(/^\+/, "")}`, password } : { email: user.email!, password },
    );
    if (wrong) {
      if (wrong.code !== "invalid_credentials") throw wrong;
      await sql`insert into core.audit_log (actor_id, action, target_type, target_id)
        values (${user.id}::uuid, 'account.delete_wrong_password', 'profile', ${user.id})`;
      return fail(403, "wrong_password", "Wrong password. Please try again.");
    }
    await check.auth.signOut({ scope: "local" });

    const [{ r }] = await sql`select core.request_deletion(${user.id}::uuid, ${scope}) as r`;
    if (!r.ok) return refuse(r.code);
    return json(200, { closing: true, scope, erase_on: r.erase_on });
  } catch (e) {
    console.error(`account-delete failed for ${user.id}: ${(e as Error).message}`);
    return refuse("delete_failed");
  }
});
