// Staging only (B365-091): the super admin makes a test merchant with an open
// store and items, and a test rider, both approved. No SMS is sent.
// POST { action: "status" } -> { merchant, rider, has_password } (what was saved)
// POST { action: "setup", merchant, rider, password } -> { store, items, open, merchant, rider }
//   Empty fields use what was saved. Safe to press again.
// POST { action: "rider_cash" } -> { rider, orders, owed_centavos, limit_centavos }
//   Adds completed orders for the test rider, to just under the cash limit (B365-094, QA M-48).
// Never deployed to production (prod-db.yml); refused on any other project here
// and again in core.setup_test_accounts. Never log numbers or the password.
import { db } from "../_shared/db.ts";
import { fail, json } from "../_shared/http.ts";
import { type QaAccounts, readAccounts } from "../_shared/qa_accounts.ts";
import { stagingAdmin } from "../_shared/staging_admin.ts";

const refusals: Record<string, string> = {
  staff_account: "One of these numbers belongs to a staff login. Use another number.",
  account_closed: "One of these accounts was deleted. Wipe the test data first, then set up again.",
  account_blocked: "One of these numbers is banned. Lift the ban first, then set up again.",
  no_test_store: "There is no live store with items yet. Tap Set up test accounts first.",
  at_limit: "The test rider is already at the cash limit. Record cash on Rider cash first.",
  no_test_rider: "There is no approved test rider yet. Tap Set up test accounts first.",
};

Deno.serve(async (req) => {
  const who = await stagingAdmin(req);
  if (who instanceof Response) return who;
  const { admin, userId } = who;
  const body = await req.json().catch(() => ({})) ?? {};

  try {
    const [row] = await db()<{ j: Partial<QaAccounts> | null }[]>`select core.qa_accounts_saved() as j`;
    const saved = row.j;
    if (body.action === "status") {
      return json(200, { merchant: saved?.merchant ?? null, rider: saved?.rider ?? null, has_password: Boolean(saved?.password) });
    }
    if (body.action === "rider_cash") {
      const [r] = await db()<{ j: Record<string, unknown> }[]>`select core.add_test_rider_orders(${userId}::uuid) as j`;
      return json(200, r.j);
    }
    if (body.action !== "setup") return fail(400, "bad_action", "Unknown action.");
    const input = readAccounts(body, saved);
    if (typeof input === "string") return fail(422, "bad_input", input);

    // Look at both numbers before anything changes: never touch a staff login.
    const find = async (phone: string) => {
      const [u] = await db()<{ id: string; role: string }[]>`
        select u.id, p.role::text from auth.users u join core.profiles p on p.id = u.id where u.phone = ${phone.slice(1)}`;
      return u;
    };
    const people = [
      { phone: input.merchant, role: "merchant", user: await find(input.merchant) },
      { phone: input.rider, role: "delivery_rider", user: await find(input.rider) },
    ];
    if (people.some((p) => p.user && !["customer", "delivery_rider", "merchant"].includes(p.user.role))) {
      return fail(422, "staff_account", refusals.staff_account);
    }

    const ids: string[] = [];
    for (const p of people) {
      // phone_confirm: the number counts as confirmed, so Auth sends no code.
      const { data, error } = p.user
        ? await admin.auth.admin.updateUserById(p.user.id, { password: input.password, phone_confirm: true })
        : await admin.auth.admin.createUser({
          phone: p.phone,
          password: input.password,
          phone_confirm: true,
          user_metadata: { signup_as: p.role },
        });
      if (error?.code === "weak_password") return fail(422, "weak_password", "Staging refuses this password as too weak. Use a longer one.");
      if (error || !data.user) throw new Error(`auth ${error?.code ?? "no_user"}`);
      ids.push(data.user.id);
    }

    const [r] = await db()<{ j: Record<string, unknown> }[]>`
      select core.setup_test_accounts(${userId}::uuid, ${ids[0]}::uuid, ${ids[1]}::uuid) as j`;
    await db()`select core.qa_accounts_save(${db().json(input)})`;
    return json(200, r.j);
  } catch (e) {
    const message = (e as Error).message;
    if (refusals[message]) return fail(422, message, refusals[message]);
    console.error(`setup-test-data: ${message}`);
    return fail(500, "setup_failed", "The set-up did not finish. Please try again.");
  }
});
