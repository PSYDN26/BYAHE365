// POST /order-place  (Idempotency-Key header required)
// Food / Pasalubong body: { store_id, quote_id, address_id, items:[{menu_item_id, qty, note?}], if_missing?: "remove"|"call_me", note?, voucher_id?, pay_store?: "rider"|"customer" }
// Pick-up at the store: the same with fulfilment: "pickup" and no quote_id or address_id (B365-073)
// Express body (the quote service decides the flow): { quote_id, pickup_text, dropoff_text, dropoff_landmark?, parcel_description,
//                 payer: "sender"|"recipient", recipient_name, recipient_phone, sender_name?, sender_phone?, note? }
// Prices are never taken from the app: the SQL function reads the menu and the quote.
import { action, fromSql, isUuid, sha256Hex } from "../_shared/action.ts";
import { db } from "../_shared/db.ts";
import { fail } from "../_shared/http.ts";

function validItems(v: unknown): boolean {
  return Array.isArray(v) && v.length > 0 && v.length <= 50 &&
    v.every((i) => typeof i === "object" && i !== null && isUuid((i as Record<string, unknown>).menu_item_id) &&
      Number.isInteger((i as Record<string, unknown>).qty) && (i as { qty: number }).qty >= 1 && (i as { qty: number }).qty <= 50);
}

Deno.serve(action(async ({ userId, key, body, raw }) => {
  const pickup = body.fulfilment === "pickup";
  if (body.fulfilment != null && !pickup && body.fulfilment !== "delivery") return fail(400, "bad_request", "Bad request.");
  if (!pickup && !isUuid(body.quote_id)) return fail(400, "bad_request", "Bad request.");
  if (pickup && !isUuid(body.store_id)) return fail(400, "bad_request", "Bad request.");
  if (body.store_id !== undefined && (!isUuid(body.store_id) || (!pickup && !isUuid(body.address_id)) || !validItems(body.items))) {
    return fail(400, "bad_request", "Bad request.");
  }
  if (body.voucher_id != null && !isUuid(body.voucher_id)) return fail(400, "bad_request", "Bad request.");
  if (body.pay_store != null && body.pay_store !== "rider" && body.pay_store !== "customer") {
    return fail(400, "bad_request", "Bad request.");
  }
  const hash = await sha256Hex(raw);
  const sql = db();
  // sql.json, never JSON.stringify(...)::jsonb: postgres.js encodes a string
  // sent to a jsonb parameter AGAIN, so SQL got a JSON string, not an object,
  // every quote_id read as null and each order failed with "fee changed"
  // (Sherwin's checkout loop, Dec 22).
  const [row] = await sql`select food.place_order(${userId}::uuid, ${key}::uuid, ${hash}, ${sql.json(body as never)}) as r`;
  return fromSql(row.r);
}));
