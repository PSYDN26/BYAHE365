// POST /otp-ticket — the app calls this right before Supabase Auth sends an SMS
// code (sign-up, resend, password reset). Body: { phone, device?, turnstile_token? }.
// Web sends a Cloudflare Turnstile token. Limits: 10 per hour per IP and per
// device (core.otp_ticket_issue). The sms-send hook spends credits only with a ticket.
// Secrets: TURNSTILE_SECRET_KEY (if unset, Turnstile is skipped: staging only).
import { db } from "../_shared/db.ts";
import { corsHeaders, fail, json } from "../_shared/http.ts";
import { cleanDevice, clientIp, TICKET_MESSAGES, toE164, verifyTurnstile } from "../_shared/otp_guard.ts";

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return fail(405, "method_not_allowed", "Use POST.");

  let body: { phone?: unknown; device?: unknown; turnstile_token?: unknown; channel?: unknown };
  try {
    body = await req.json();
  } catch {
    return fail(400, "bad_request", "Please try again.");
  }
  const phone = toE164(body.phone);
  if (!phone) return fail(400, "bad_phone", TICKET_MESSAGES.bad_phone);
  const ip = clientIp(req.headers);
  const channel = body.channel === "web" ? "web" : "app";

  const secret = Deno.env.get("TURNSTILE_SECRET_KEY") ?? "";
  if (channel === "web" && secret) {
    const token = typeof body.turnstile_token === "string" ? body.turnstile_token : "";
    if (!(await verifyTurnstile(secret, token, ip))) {
      return fail(403, "captcha", TICKET_MESSAGES.captcha);
    }
  }

  try {
    const [row] = await db()`select ok, reason from core.otp_ticket_issue(${phone}, ${ip}, ${cleanDevice(body.device)}, ${channel})`;
    if (!row?.ok) {
      const reason = String(row?.reason ?? "bad_request");
      return fail(reason === "bad_phone" ? 400 : 429, reason, TICKET_MESSAGES[reason] ?? "Please try again later.");
    }
    return json(200, { ok: true });
  } catch (e) {
    console.error(`otp-ticket failed: ${(e as Error).message}`);
    return fail(500, "server_error", "Please try again.");
  }
});
