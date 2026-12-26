// Supabase Auth "Send SMS" hook → Semaphore OTP (Philippines).
// Plan: docs/flutter-plan/10 Architecture/SMS OTP (Semaphore).md  (D32)
//
// Supabase Auth makes and checks the 6-digit code. This function only delivers it.
// Secrets (never in Git): SEMAPHORE_API_KEY, SEMAPHORE_SENDER_NAME, SEND_SMS_HOOK_SECRET.
// Limits (1 per 60 s, 5 per hour, 10 per day per number, an unused otp-ticket
// from the app, whole-app stop at 1500 per hour) are checked in the database by
// core.otp_try_reserve() BEFORE any Semaphore credit is spent.

import { Webhook } from "npm:standardwebhooks@1.0.0";
import { db } from "../_shared/db.ts";

const SEMAPHORE_OTP_URL = "https://api.semaphore.co/api/v4/otp";
const OTP_TTL_MINUTES = 5;

type HookPayload = {
  user: { id: string; phone?: string };
  sms: { otp: string };
};

type SemaphoreMessage = {
  message_id: number;
  status: string; // Queued | Pending | Sent | Failed | Refunded
  recipient: string;
};

function requireEnv(name: string): string {
  const value = Deno.env.get(name);
  if (!value) throw new Error(`Missing secret: ${name}`);
  return value;
}

/** Converts any PH mobile format to 639XXXXXXXXX. Returns null if it is not a PH mobile number. */
export function toSemaphoreNumber(phone: string): string | null {
  const digits = phone.replace(/\D/g, "");
  if (/^639\d{9}$/.test(digits)) return digits;
  if (/^09\d{9}$/.test(digits)) return `63${digits.slice(1)}`;
  if (/^9\d{9}$/.test(digits)) return `63${digits}`;
  return null;
}

/** The message must never start with "TEST" (Semaphore silently drops those). */
export function otpMessage(): string {
  return `Your Byahe365 code is {otp}. It expires in ${OTP_TTL_MINUTES} minutes. Never share this code, even with Byahe365 staff.`;
}

function errorResponse(httpCode: number, message: string): Response {
  return new Response(JSON.stringify({ error: { http_code: httpCode, message } }), {
    status: httpCode,
    headers: { "Content-Type": "application/json" },
  });
}

Deno.serve(async (req) => {
  if (req.method !== "POST") return errorResponse(405, "Method not allowed");

  // 1. Verify the call really comes from Supabase Auth.
  let payload: HookPayload;
  try {
    const secret = requireEnv("SEND_SMS_HOOK_SECRET").replace("v1,whsec_", "");
    const body = await req.text();
    payload = new Webhook(secret).verify(body, Object.fromEntries(req.headers)) as HookPayload;
  } catch (_e) {
    return errorResponse(401, "Invalid hook signature");
  }

  // 2. Check the number (Semaphore sends to PH numbers only).
  const number = toSemaphoreNumber(payload.user.phone ?? "");
  if (!number) return errorResponse(400, "Only Philippine mobile numbers can get an SMS code. Use email instead.");

  // 3. Cost and abuse guard. Refuse before spending credits.
  const e164 = `+${number}`;
  let sendId: number;
  try {
    const [row] = await db()`select send_id, reason from core.otp_try_reserve(${e164})`;
    if (!row?.send_id) {
      const reason = String(row?.reason ?? "");
      const message = reason === "wait_60_seconds"
        ? "Please wait 60 seconds before asking for a new code."
        : reason === "no_ticket"
        ? "Please tap Send code again."
        : reason === "global_limit"
        ? "SMS codes are busy right now. Please try again later."
        : "Too many codes for this number. Please try again later.";
      return errorResponse(429, message);
    }
    sendId = Number(row.send_id);
  } catch (e) {
    console.error(`otp limit check failed: ${(e as Error).message}`);
    return errorResponse(500, "SMS could not be sent. Please try again.");
  }

  // 4. Send through Semaphore's OTP route (2 credits per SMS). The code is passed in, never logged.
  try {
    const form = new URLSearchParams({
      apikey: requireEnv("SEMAPHORE_API_KEY"),
      number,
      message: otpMessage(),
      sendername: Deno.env.get("SEMAPHORE_SENDER_NAME") ?? "BYAHE365",
      code: payload.sms.otp,
    });
    const res = await fetch(SEMAPHORE_OTP_URL, {
      method: "POST",
      headers: { "Content-Type": "application/x-www-form-urlencoded" },
      body: form,
    });

    if (!res.ok) {
      console.error(`semaphore http ${res.status} for user ${payload.user.id}`);
      return errorResponse(502, "SMS provider error. Please try again.");
    }

    const sent = (await res.json()) as SemaphoreMessage[];
    const first = Array.isArray(sent) ? sent[0] : undefined;
    if (!first || first.status === "Failed" || first.status === "Refunded") {
      console.error(`semaphore status ${first?.status ?? "none"} for user ${payload.user.id}`);
      await db()`update core.otp_sends set ok = false where id = ${sendId}`;
      return errorResponse(502, "SMS could not be sent. Please try again.");
    }

    await db()`update core.otp_sends set ok = true, provider_message_id = ${String(first.message_id)} where id = ${sendId}`;
    console.log(`otp sms queued: message_id=${first.message_id} user=${payload.user.id}`);
    // Auth's HTTP hook parser requires application/json even for an empty output.
    return new Response(JSON.stringify({}), {
      status: 200,
      headers: { "Content-Type": "application/json" },
    });
  } catch (e) {
    console.error(`sms-send failed for user ${payload.user.id}: ${(e as Error).message}`);
    return errorResponse(500, "SMS could not be sent. Please try again.");
  }
});
