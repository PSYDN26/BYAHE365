import { assertEquals } from "jsr:@std/assert@1";
import { buildCallMessage, buildMessage, ringSeconds } from "./fcm.ts";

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

Deno.test("a call is data only on Android, so the app rings by itself when closed", () => {
  const m = buildCallMessage({
    ...base,
    title: "Incoming call",
    data: { type: "call", call_id: "c1", expires_at: String(Date.now() + 40_000) },
  });
  assertEquals("notification" in m, false);
  assertEquals("notification" in m.android, false);
  assertEquals(m.android.priority, "HIGH");
  assertEquals(m.android.ttl, "40s");
  assertEquals(m.webpush.notification.requireInteraction, true);
  assertEquals(m.apns.payload.aps.alert.title, "Incoming call");
});

Deno.test("a call that is over is not sent", () => {
  assertEquals(ringSeconds({ expires_at: "1000" }, 2000), 0);
  assertEquals(ringSeconds({}, 2000), 0);
  assertEquals(ringSeconds({ expires_at: "32000" }, 2000), 30);
});

Deno.test("a missed call replaces the ringing alert", () => {
  const m = buildMessage({ ...base, data: { type: "call_missed", call_id: "c1" } });
  assertEquals(m.android.notification.tag, "call-c1");
});

Deno.test("a new order uses the voice channel, other alerts do not", () => {
  const m = buildMessage({ ...base, alert: true, data: { sound: "new_order" } });
  assertEquals(m.android.notification.channel_id, "byahe_new_order");
  // Order steps and chat pop up on the screen too (B365-104).
  assertEquals(buildMessage({ ...base }).android.notification.channel_id, "byahe_updates");
  assertEquals(m.android.notification.sound, "new_order");
  assertEquals(m.apns.payload.aps.sound, "alert.caf");
});
