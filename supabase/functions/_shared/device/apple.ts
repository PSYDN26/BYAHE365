// Apple App Attest: a real iPhone runs our app (B365-089).
// https://developer.apple.com/documentation/devicecheck/validating-apps-that-connect-to-your-server
import { p256, p384 } from "npm:@noble/curves@2.5.2/nist.js";
import { sha256, sha384 } from "npm:@noble/hashes@2.5.1/sha2.js";
import { type Cbor, type Cert, cbor, certificate, der, parts } from "./der.ts";

/** Apple App Attestation Root CA, https://www.apple.com/certificateauthority/private */
const ROOT = "MIICITCCAaegAwIBAgIQC/O+DvHN0uD7jG5yH2IXmDAKBggqhkjOPQQDAzBSMSYwJAYDVQQDDB1BcHBsZSBBcHAgQXR0ZXN0YXRpb24gUm9vdCBDQTETMBEGA1UECgwKQXBwbGUgSW5jLjETMBEGA1UECAwKQ2FsaWZvcm5pYTAeFw0yMDAzMTgxODMyNTNaFw00NTAzMTUwMDAwMDBaMFIxJjAkBgNVBAMMHUFwcGxlIEFwcCBBdHRlc3RhdGlvbiBSb290IENBMRMwEQYDVQQKDApBcHBsZSBJbmMuMRMwEQYDVQQIDApDYWxpZm9ybmlhMHYwEAYHKoZIzj0CAQYFK4EEACIDYgAERTHhmLW07ATaFQIEVwTtT4dyctdhNbJhFs/Ii2FdCgAHGbpphY3+d8qjuDngIN3WVhQUBHAoMeQ/cLiP1sOUtgjqK9auYen1mMEvRq9Sk3Jm5X8U62H+xTD3FE9TgS41o0IwQDAPBgNVHRMBAf8EBTADAQH/MB0GA1UdDgQWBBSskRBTM72+aEH/pwyp5frq5eWKoTAOBgNVHQ8BAf8EBAMCAQYwCgYIKoZIzj0EAwMDaAAwZQIwQgFGnByvsiVbpTKwSga0kP0e8EeDS4+sQmTvb7vn53O5+FRXgeLhpJ06ysC5PrOyAjEAp5U4xDgEgllF7En3VcE3iexZZtKeYnpqtijVoyFraWVIyd/dganmrduC1bmTBGwD";
const NONCE = "2a864886f763640802"; // 1.2.840.113635.100.8.2

export const bytes = (s: string): Uint8Array =>
  Uint8Array.from(atob(s.replace(/-/g, "+").replace(/_/g, "/").replace(/\s/g, "")), (c) => c.charCodeAt(0));

export const same = (a: Uint8Array, b: Uint8Array): boolean => a.length === b.length && a.every((x, i) => x === b[i]);

function signed(c: Cert, by: Uint8Array): boolean {
  const curve = by.length === 65 ? p256 : by.length === 97 ? p384 : null;
  const hash = { "2a8648ce3d040302": sha256, "2a8648ce3d040303": sha384 }[c.algorithm];
  if (!curve || !hash) return false;
  // Both sides give s as it is, so a high s is normal.
  return curve.verify(c.signature, hash(c.tbs), by, { prehash: false, lowS: false, format: "der" });
}

export type AppleAnswer = {
  /** Hash of "TEAM.bundle", the app that asked. */
  appId: Uint8Array;
  development: boolean;
  /** How the app got on the phone (Apple's ValidationCategory): 2 TestFlight, 3 development, 4 App Store, 5 ad hoc. */
  category: number | null;
};

/** Checks everything that Apple signed. Throws when anything is wrong. */
export function checkApple(attestation: Uint8Array, keyId: Uint8Array, clientData: Uint8Array, now = Date.now()): AppleAnswer {
  const whole = cbor(attestation).value;
  const get = (m: Cbor | undefined, k: string) => (m instanceof Map ? m.get(k) : undefined);
  const auth = get(whole, "authData");
  const chain = get(get(whole, "attStmt"), "x5c");
  if (get(whole, "fmt") !== "apple-appattest" || !(auth instanceof Uint8Array) || !Array.isArray(chain) || chain.length !== 2) {
    throw new Error("apple: format");
  }
  const [leaf, middle] = chain.map((c) => certificate(c as Uint8Array));
  const root = certificate(bytes(ROOT));
  if (!middle.ca || leaf.ca || !signed(middle, root.key) || !signed(leaf, middle.key)) throw new Error("apple: chain");
  for (const c of [leaf, middle]) {
    if (now < c.from - 300_000 || now > c.until) throw new Error("apple: dates");
  }
  const box = leaf.extensions.get(NONCE);
  if (!box) throw new Error("apple: nonce");
  const nonce = der(parts(der(box).body)[0].body);
  const joined = new Uint8Array(auth.length + clientData.length);
  joined.set(auth);
  joined.set(clientData, auth.length);
  if (nonce.tag !== 0x04 || !same(nonce.body, sha256(joined))) throw new Error("apple: nonce");
  if (auth.length < 87 || !same(sha256(leaf.key), keyId)) throw new Error("apple: key");
  // rpId 32, flags 1, counter 4, aaguid 16, id length 2, id 32, key, extensions
  const view = new DataView(auth.buffer, auth.byteOffset, auth.length);
  if (view.getUint32(33) !== 0 || view.getUint16(53) !== 32 || !same(auth.subarray(55, 87), keyId)) throw new Error("apple: key");
  const where = new TextDecoder().decode(auth.subarray(37, 53));
  const development = where === "appattestdevelop" || where === "appattestsandbox";
  if (!development && where !== "appattest\0\0\0\0\0\0\0") throw new Error("apple: place");
  let category: number | null = null;
  try {
    const more = cbor(auth, cbor(auth, 87).next).value;
    const c = get(more, "apple_validation_category_01");
    if (c instanceof Uint8Array && c.length === 4) category = new DataView(c.buffer, c.byteOffset, 4).getUint32(0, true);
  } catch {
    // Older iOS versions do not send it.
  }
  return { appId: auth.slice(0, 32), development, category };
}
