import { assertEquals, assertThrows } from "jsr:@std/assert@1";
import { bytes, checkApple } from "./apple.ts";
import { SAMPLE, SAMPLE_KEY } from "./apple_sample.ts";
import { appleApp, challenge, checkDevice, readGoogle } from "./check.ts";

const text = (s: string) => new TextEncoder().encode(s);
const day = Date.UTC(2026, 3, 21);
const sample = () => checkApple(bytes(SAMPLE), bytes(SAMPLE_KEY), text("example_server_challenge"), day);

Deno.test("Apple's own sample passes", () => {
  const a = sample();
  assertEquals([a.development, a.category], [false, 1]);
  assertEquals(appleApp(a.appId, false, "1234567890"), "other", "the sample is not our app");
  assertEquals(appleApp(a.appId, false, ""), null, "no team id yet: not known");
});

Deno.test("anything changed in it fails", () => {
  const key = bytes(SAMPLE_KEY);
  assertThrows(() => checkApple(bytes(SAMPLE), key, text("another selfie"), day), Error, "nonce");
  assertThrows(() => checkApple(bytes(SAMPLE), key, text("example_server_challenge"), Date.UTC(2026, 11, 30)), Error, "dates");
  assertThrows(() => checkApple(bytes(SAMPLE), key.map((x) => x ^ 1), text("example_server_challenge"), day), Error, "key");
  // One bit at a time, in the certificates and the signed data.
  const good = bytes(SAMPLE);
  for (const at of [200, 600, 1000, 1200, 1500, 1690, good.length - 200]) {
    const bad = good.slice();
    bad[at] ^= 1;
    assertThrows(() => checkApple(bad, key, text("example_server_challenge"), day));
  }
});

const wanted = btoa(String.fromCharCode(...challenge("s1"))).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
Deno.test("the app signs the same text", () => {
  // byahe_device_test.dart checks the same value.
  assertEquals(wanted, "GJbRcn2iSBRuXXXKY0kCRRMwqYOoUodJg4YcnjoBGu4");
});

const pack = "com.byahe365.app";
const CERT = "6D98Jo05GQK1iSfq4aNnJimqBQ6klZrmznd3khx07e0";
const answer = (app: object, labels?: string[], more = {}) => ({
  requestDetails: { requestPackageName: pack, requestHash: wanted, timestampMillis: "1000000", ...more },
  appIntegrity: app,
  deviceIntegrity: labels ? { deviceRecognitionVerdict: labels } : {},
});
const sideloaded = { appRecognitionVerdict: "UNRECOGNIZED_VERSION", packageName: pack, certificateSha256Digest: [CERT] };

Deno.test("Google: an APK that is not from the store", () => {
  const read = (p: unknown, staging = true) => {
    const { real, app, why } = readGoogle(p, pack, wanted, staging, 1_000_500);
    return [real, app, why];
  };
  assertEquals(read(answer(sideloaded, ["MEETS_DEVICE_INTEGRITY"])), [true, "test", undefined]);
  assertEquals(read(answer(sideloaded, ["MEETS_DEVICE_INTEGRITY"]), false), [true, "other", undefined], "the test key counts on staging only");
  assertEquals(read(answer({ ...sideloaded, certificateSha256Digest: ["x"] }, ["MEETS_DEVICE_INTEGRITY"])), [true, "other", undefined]);
  assertEquals(read(answer({ appRecognitionVerdict: "PLAY_RECOGNIZED", packageName: pack }, ["MEETS_DEVICE_INTEGRITY"]), false), [true, "store", undefined]);
  assertEquals(read(answer({ appRecognitionVerdict: "UNEVALUATED" })), [false, null, undefined], "an emulator or a rooted phone");
  assertEquals(read(answer(sideloaded, ["MEETS_DEVICE_INTEGRITY"], { requestHash: "other" })), [null, null, "other_request"]);
  assertEquals(read(answer(sideloaded, ["MEETS_DEVICE_INTEGRITY"], { timestampMillis: "-9000000" })), [null, null, "old"]);
  assertEquals(read(undefined), [null, null, "other_request"]);
});

Deno.test("no answer never stops the check", async () => {
  assertEquals(await checkDevice(null, "s1"), { os: "none", real: null, app: null });
  assertEquals(await checkDevice({ os: "web" }, "s1"), { os: "web", real: null, app: null });
  assertEquals(await checkDevice({ os: "android", why: "no_play" }, "s1"), { os: "android", real: null, app: null, why: "no_play" });
  assertEquals(await checkDevice({ os: "android", why: "<b>hi</b>" }, "s1"), { os: "android", real: null, app: null, why: "unknown" });
  assertEquals((await checkDevice({ os: "android", app: pack, token: "x" }, "s1")).why, "no_answer", "no Google account set here");
  assertEquals((await checkDevice({ os: "ios", token: "AAAA", key: "AAAA" }, "s1")).real, null);
});
