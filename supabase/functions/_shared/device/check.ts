// Is this a real phone with our real app? (B365-089, D59)
//
// The app asks Google (Play Integrity) or Apple (App Attest) for a signed
// answer that is good for ONE selfie: the server's own id of that selfie is in
// it. We check the answer here. What it does NOT prove: that the picture came
// from the camera. The colors and the live steps are for that.
import { sha256 } from "npm:@noble/hashes@2.5.1/sha2.js";
import { googleToken, serviceAccount } from "../fcm.ts";
import { STAGING_URL } from "../wipe.ts";
import { bytes, checkApple, same } from "./apple.ts";

export type Device = {
  os: "android" | "ios" | "web" | "none";
  /** true = Google or Apple says it is a real, unchanged phone. null = no answer. */
  real: boolean | null;
  /** store = from the store. ours = our signature. test = the test signature
   * (public, staging only). other = not our app. null = not known. */
  app: "store" | "ours" | "test" | "other" | null;
  /** Why there is no answer. A short code, never anything about the person. */
  why?: string;
  /** false = we have no Apple team id yet, so no iPhone is held back for this. */
  setup?: false;
};

const APPS = ["com.byahe365.app", "com.byahe365.partner"];
/** tools/android/staging-debug.keystore. Anyone can sign with it, so it counts on staging only. */
const TEST_CERT = "6D98Jo05GQK1iSfq4aNnJimqBQ6klZrmznd3khx07e0";
const PLAY = "https://www.googleapis.com/auth/playintegrity";

const hash = (s: string) => sha256(new TextEncoder().encode(s));
/** What the app asks for: `selfieChallenge` in feature_profile. */
export const challenge = (selfieId: string): Uint8Array => hash(`byahe365-selfie:${selfieId}`);
const b64url = (b: Uint8Array) => btoa(String.fromCharCode(...b)).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
const code = (x: unknown) => (typeof x === "string" && /^[a-z0-9_-]{1,40}$/i.test(x) ? x.toLowerCase() : "unknown");

async function google(pack: string, token: string): Promise<Response> {
  const sa = serviceAccount();
  if (!sa) throw new Error("no account");
  return await fetch(`https://playintegrity.googleapis.com/v1/${pack}:decodeIntegrityToken`, {
    method: "POST",
    headers: { Authorization: `Bearer ${await googleToken(sa, PLAY)}`, "Content-Type": "application/json" },
    body: JSON.stringify({ integrity_token: token }),
    signal: AbortSignal.timeout(8000),
  });
}

/** After a deploy: "ready", or what is still missing in the Google Cloud project. */
export async function googleState(): Promise<string> {
  try {
    const res = await google(APPS[0], "not-a-token");
    if (res.status === 400) return "ready";
    const body = await res.json().catch(() => ({}));
    return code(body?.error?.details?.find((d: { reason?: string }) => d.reason)?.reason ?? `http_${res.status}`);
  } catch (e) {
    return code(e instanceof Error ? e.message.replace(/\W+/g, "_").slice(0, 40) : "failed");
  }
}

// deno-lint-ignore no-explicit-any
export function readGoogle(p: any, pack: string, wanted: string, staging: boolean, now = Date.now()): Device {
  const no = (why: string): Device => ({ os: "android", real: null, app: null, why });
  const r = p?.requestDetails;
  if (r?.requestPackageName !== pack || String(r?.requestHash).replace(/=+$/, "") !== wanted) return no("other_request");
  if (Math.abs(now - Number(r.timestampMillis)) > 30 * 60_000) return no("old");
  const labels: string[] = p.deviceIntegrity?.deviceRecognitionVerdict ?? [];
  const real = labels.includes("MEETS_DEVICE_INTEGRITY") || labels.includes("MEETS_STRONG_INTEGRITY");
  const a = p.appIntegrity ?? {};
  let app: Device["app"] = null;
  if (a.appRecognitionVerdict === "PLAY_RECOGNIZED" && a.packageName === pack) app = "store";
  else if (a.appRecognitionVerdict === "UNRECOGNIZED_VERSION") {
    const certs: string[] = (a.certificateSha256Digest ?? []).map((c: string) => c.replace(/=+$/, ""));
    app = staging && a.packageName === pack && certs.length === 1 && certs[0] === TEST_CERT ? "test" : "other";
  }
  return { os: "android", real, app };
}

async function android(b: Record<string, unknown>, wanted: Uint8Array): Promise<Device> {
  const no = (why: string): Device => ({ os: "android", real: null, app: null, why });
  if (typeof b.token !== "string" || b.token.length > 20_000) return no(code(b.why));
  if (!APPS.includes(b.app as string)) return no("other_package");
  const res = await google(b.app as string, b.token);
  if (!res.ok) {
    await res.body?.cancel();
    return no(`google_${res.status}`);
  }
  return readGoogle((await res.json()).tokenPayloadExternal, b.app as string, b64url(wanted), onStaging());
}

/** The team id is not in the code: Supabase secret APPLE_TEAM_ID. */
export function appleApp(appId: Uint8Array, development: boolean, team = Deno.env.get("APPLE_TEAM_ID") ?? ""): Device["app"] {
  if (!/^[A-Z0-9]{10}$/.test(team)) return null;
  // Some tools that put an app on an iPhone add the team id at the end.
  const ours = APPS.flatMap((a) => [`${team}.${a}`, `${team}.${a}.${team}`]);
  return ours.some((id) => same(hash(id), appId)) ? (development ? "test" : "ours") : "other";
}

function ios(b: Record<string, unknown>, wanted: Uint8Array): Device {
  const no = (why: string): Device => ({ os: "ios", real: null, app: null, why });
  if (typeof b.token !== "string" || typeof b.key !== "string" || b.token.length > 40_000) return no(code(b.why));
  try {
    const a = checkApple(bytes(b.token), bytes(b.key), wanted);
    const app = appleApp(a.appId, a.development);
    // A development build runs only on phones that the team itself added.
    return { os: "ios", real: true, app: app === "test" && !onStaging() ? "other" : app, ...(app === null ? { why: "no_team" } : {}) };
  } catch (e) {
    return no(code(e instanceof Error ? e.message.replace(/\W+/g, "_") : "failed"));
  }
}

export const hasTeam = () => /^[A-Z0-9]{10}$/.test(Deno.env.get("APPLE_TEAM_ID") ?? "");
const onStaging = () => Deno.env.get("SUPABASE_URL") === STAGING_URL;

/** Never throws: no answer is an answer too, and the rules are in SQL (kyc_private.phone_state). */
export async function checkDevice(body: unknown, selfieId: string): Promise<Device> {
  const b = (body && typeof body === "object" ? body : {}) as Record<string, unknown>;
  try {
    if (b.os === "android") return await android(b, challenge(selfieId));
    if (b.os === "ios") {
      const answer = ios(b, challenge(selfieId));
      return hasTeam() ? answer : { ...answer, setup: false };
    }
  } catch {
    return { os: b.os as "android" | "ios", real: null, app: null, why: "no_answer" };
  }
  return { os: b.os === "web" ? "web" : "none", real: null, app: null };
}
