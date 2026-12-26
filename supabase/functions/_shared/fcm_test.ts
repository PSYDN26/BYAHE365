import { assertEquals } from "jsr:@std/assert@1";
import { buildMessage } from "./fcm.ts";

const base = { token: "t", title: "Order BY-1", body: "Step 2 of 6", data: {}, alert: false };

Deno.test("order progress replaces the same notification on every platform", () => {
  const m = buildMessage({ ...base, collapse: "order-123" });
  assertEquals(m.android.notification.tag, "order-123");
  assertEquals(m.apns.headers["apns-collapse-id"], "order-123");
  assertEquals(m.webpush.notification, { tag: "order-123", renotify: true });
});

Deno.test("other alerts keep their own notification", () => {
  const m = buildMessage({ ...base, alert: true });
  assertEquals("tag" in m.android.notification, false);
  assertEquals("apns-collapse-id" in m.apns.headers, false);
  assertEquals("notification" in m.webpush, false);
  assertEquals(m.android.notification.channel_id, "byahe_alert");
});

Deno.test("a collapse key longer than APNs allows is dropped", () => {
  const m = buildMessage({ ...base, collapse: "x".repeat(65) });
  assertEquals("tag" in m.android.notification, false);
});
