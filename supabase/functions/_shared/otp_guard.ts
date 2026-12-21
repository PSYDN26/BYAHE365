// Pure helpers for otp-ticket and ops-watch. No secrets here; fetch is passed in
// so tests run with mocks and never send a real SMS or call Cloudflare.

export type Fetch = typeof fetch;

/** First address in x-forwarded-for (set by the Supabase edge), else "unknown". */
export function clientIp(headers: Headers): string {
  const forwarded = headers.get("x-forwarded-for") ?? "";
  const first = forwarded.split(",")[0]?.trim();
  const ip = first || headers.get("x-real-ip")?.trim() || "unknown";
  return ip.slice(0, 64);
}

/** 09XXXXXXXXX, 639XXXXXXXXX or +639XXXXXXXXX → +639XXXXXXXXX, else null. */
export function toE164(phone: unknown): string | null {
  if (typeof phone !== "string") return null;
  const digits = phone.replace(/\D/g, "");
  if (/^639\d{9}$/.test(digits)) return `+${digits}`;
  if (/^09\d{9}$/.test(digits)) return `+63${digits.slice(1)}`;
  if (/^9\d{9}$/.test(digits)) return `+63${digits}`;
  return null;
}

/** Device id from the app: 8 to 64 safe characters, else null. */
export function cleanDevice(device: unknown): string | null {
  if (typeof device !== "string") return null;
  return /^[A-Za-z0-9_-]{8,64}$/.test(device) ? device : null;
}

export const TURNSTILE_VERIFY_URL = "https://challenges.cloudflare.com/turnstile/v0/siteverify";

/** Checks a Turnstile token with Cloudflare. Returns true only on success. */
export async function verifyTurnstile(
  secret: string,
  token: string,
  ip: string,
  fetcher: Fetch = fetch,
): Promise<boolean> {
  if (!token || token.length > 2048) return false;
  const form = new URLSearchParams({ secret, response: token });
  if (ip !== "unknown") form.set("remoteip", ip);
  try {
    const res = await fetcher(TURNSTILE_VERIFY_URL, { method: "POST", body: form });
    if (!res.ok) return false;
    const body = await res.json() as { success?: boolean };
    return body.success === true;
  } catch {
    return false;
  }
}

export const TICKET_MESSAGES: Record<string, string> = {
  bad_phone: "Enter a PH mobile number, like 0917 123 4567.",
  ip_limit: "Too many codes from this network. Please try again in an hour.",
  device_limit: "Too many codes from this phone. Please try again in an hour.",
  captcha: "Please complete the security check and try again.",
};

export const SEMAPHORE_ACCOUNT_URL = "https://api.semaphore.co/api/v4/account";

export type CreditCheck =
  | { kind: "ok"; balance: number }
  | { kind: "low"; balance: number }
  | { kind: "down"; status: number };

/** Reads the Semaphore balance. The API key is sent, never logged. */
export async function checkSemaphoreCredit(
  apiKey: string,
  lowAt: number,
  fetcher: Fetch = fetch,
): Promise<CreditCheck> {
  try {
    const res = await fetcher(`${SEMAPHORE_ACCOUNT_URL}?apikey=${encodeURIComponent(apiKey)}`);
    if (!res.ok) return { kind: "down", status: res.status };
    const body = await res.json() as { credit_balance?: number | string };
    const balance = Number(body.credit_balance);
    if (!Number.isFinite(balance)) return { kind: "down", status: 0 };
    return balance < lowAt ? { kind: "low", balance } : { kind: "ok", balance };
  } catch {
    return { kind: "down", status: 0 };
  }
}

export function sameSecret(a: string, b: string): boolean {
  if (a.length !== b.length) return false;
  let diff = 0;
  for (let i = 0; i < a.length; i++) diff |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return diff === 0;
}
