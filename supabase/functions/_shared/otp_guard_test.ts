import { assertEquals } from "jsr:@std/assert@1";
import { checkSemaphoreCredit, cleanDevice, clientIp, toE164, verifyTurnstile } from "./otp_guard.ts";

const respond = (status: number, body: unknown): typeof fetch => () =>
  Promise.resolve(new Response(JSON.stringify(body), { status }));

Deno.test("client IP is the first forwarded address", () => {
  assertEquals(clientIp(new Headers({ "x-forwarded-for": "203.0.113.7, 10.0.0.1" })), "203.0.113.7");
  assertEquals(clientIp(new Headers()), "unknown");
});

Deno.test("phone and device cleaning", () => {
  assertEquals(toE164("0917 123 4567"), "+639171234567");
  assertEquals(toE164("+639171234567"), "+639171234567");
  assertEquals(toE164("+14155550100"), null);
  assertEquals(cleanDevice("abc"), null);
  assertEquals(cleanDevice("0190f0aa-7d2b-7c3e"), "0190f0aa-7d2b-7c3e");
});

Deno.test("turnstile success and failure (mocked Cloudflare)", async () => {
  assertEquals(await verifyTurnstile("s", "tok", "1.2.3.4", respond(200, { success: true })), true);
  assertEquals(await verifyTurnstile("s", "tok", "1.2.3.4", respond(200, { success: false })), false);
  assertEquals(await verifyTurnstile("s", "", "1.2.3.4", respond(200, { success: true })), false);
  assertEquals(await verifyTurnstile("s", "tok", "1.2.3.4", () => Promise.reject(new Error("x"))), false);
});

Deno.test("semaphore credit check (mocked)", async () => {
  assertEquals(await checkSemaphoreCredit("k", 1000, respond(200, { credit_balance: 5000 })), { kind: "ok", balance: 5000 });
  assertEquals(await checkSemaphoreCredit("k", 1000, respond(200, { credit_balance: "250" })), { kind: "low", balance: 250 });
  assertEquals(await checkSemaphoreCredit("k", 1000, respond(401, {})), { kind: "down", status: 401 });
});
