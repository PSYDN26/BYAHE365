// POST /rider-grab  (Idempotency-Key header required)
// Body: { order_id }. First rider wins; others get 409 taken.
import { action, fromSql, isUuid } from "../_shared/action.ts";
import { db } from "../_shared/db.ts";
import { fail } from "../_shared/http.ts";

Deno.serve(action(async ({ userId, key, body }) => {
  if (!isUuid(body.order_id)) return fail(400, "bad_request", "Bad request.");
  const [row] = await db()`select food.rider_grab(${userId}::uuid, ${key}::uuid, ${body.order_id}::uuid) as r`;
  return fromSql(row.r);
}));
