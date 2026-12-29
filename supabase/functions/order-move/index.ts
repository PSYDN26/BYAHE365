// POST /order-move  (Idempotency-Key header required)
// Body: { order_id, from, to, note?, prep_minutes? } (prep_minutes: restaurants, with to = accepted). "from" is the status the user saw; if the
// order already moved, the answer is 409 already_moved (no double accept).
import { action, fromSql, isUuid } from "../_shared/action.ts";
import { db } from "../_shared/db.ts";
import { fail } from "../_shared/http.ts";

const STATUS = /^[a-z_]{3,30}$/;

Deno.serve(action(async ({ userId, key, body }) => {
  const { order_id, from, to } = body;
  const note = typeof body.note === "string" ? body.note.slice(0, 500) : null;
  if (!isUuid(order_id) || typeof from !== "string" || typeof to !== "string" || !STATUS.test(from) || !STATUS.test(to)) {
    return fail(400, "bad_request", "Bad request.");
  }
  const prep = body.prep_minutes ?? null;
  if (prep !== null && !(Number.isInteger(prep) && (prep as number) >= 0 && (prep as number) <= 999)) {
    return fail(400, "bad_request", "Bad request.");
  }
  try {
    const [row] = await db()`select food.order_move(${userId}::uuid, ${key}::uuid, ${order_id}::uuid,
      ${from}::food.order_status, ${to}::food.order_status, ${note}, ${prep as number | null}::int) as r`;
    return fromSql(row.r);
  } catch (e) {
    // Unknown enum value.
    if ((e as { code?: string }).code === "22P02") return fail(400, "bad_request", "Bad request.");
    throw e;
  }
}));
