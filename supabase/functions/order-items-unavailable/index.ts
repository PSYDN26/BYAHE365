// POST /order-items-unavailable  (Idempotency-Key header required, D24)
// Body: { order_id, order_item_ids: [uuid] }. Merchant marks items before Accept.
// Marking the same items twice gives the same result.
import { action, fromSql, isUuid } from "../_shared/action.ts";
import { db } from "../_shared/db.ts";
import { fail } from "../_shared/http.ts";

Deno.serve(action(async ({ userId, body }) => {
  const ids = body.order_item_ids;
  if (!isUuid(body.order_id) || !Array.isArray(ids) || ids.length === 0 || ids.length > 50 || !ids.every(isUuid)) {
    return fail(400, "bad_request", "Bad request.");
  }
  const [row] = await db()`select food.mark_items_unavailable(${userId}::uuid, ${body.order_id}::uuid, ${ids}::uuid[]) as r`;
  return fromSql(row.r);
}));
