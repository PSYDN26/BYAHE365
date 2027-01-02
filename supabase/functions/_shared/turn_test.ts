import { assertEquals, assertThrows } from "jsr:@std/assert@1";
import { cleanIce, manilaMonth, sumUsage } from "./turn.ts";

Deno.test("Manila month rolls over at 4 PM UTC on the last day", () => {
  assertEquals(manilaMonth(new Date("2026-12-31T15:59:00Z")).label, "2026-12");
  assertEquals(manilaMonth(new Date("2026-12-31T16:00:00Z")), { from: "2027-01-01", to: "2027-02-01", label: "2027-01" });
});

Deno.test("usage sums egress and ingress", () => {
  const body = { data: { viewer: { accounts: [{ callsTurnUsageAdaptiveGroups: [
    { sum: { egressBytes: 100, ingressBytes: 50 } },
    { sum: { egressBytes: 1, ingressBytes: 2 } },
  ] }] } } };
  assertEquals(sumUsage(body), 153);
  assertEquals(sumUsage({ data: { viewer: { accounts: [] } } }), 0);
  assertThrows(() => sumUsage({ errors: [{ message: "no" }] }));
});

Deno.test("ICE servers keep urls, username and credential only", () => {
  const ice = cleanIce({ iceServers: [
    { urls: ["stun:stun.cloudflare.com:3478"] },
    { urls: ["turn:turn.cloudflare.com:3478?transport=udp"], username: "u", credential: "c", extra: 1 },
    { nope: true },
  ] });
  assertEquals(ice.length, 2);
  assertEquals(ice[1], { urls: ["turn:turn.cloudflare.com:3478?transport=udp"], username: "u", credential: "c" });
  assertEquals(cleanIce(null), []);
});
