// POST /ops-watch — pg_cron calls this every hour (x-cron-secret header).
// Checks the Semaphore credit balance and raises a staff alert when it is low
// (core.ops_alert_raise pushes it to managers). Secrets: CRON_SECRET,
// SEMAPHORE_API_KEY, optional SEMAPHORE_LOW_CREDIT (default 1000).
import { db } from "../_shared/db.ts";
import { fail, json } from "../_shared/http.ts";
import { checkSemaphoreCredit, sameSecret } from "../_shared/otp_guard.ts";

Deno.serve(async (req) => {
  if (req.method !== "POST") return fail(405, "method_not_allowed", "Use POST.");
  const secret = Deno.env.get("CRON_SECRET") ?? "";
  if (!secret || !sameSecret(req.headers.get("x-cron-secret") ?? "", secret)) {
    return fail(401, "unauthorized", "Unauthorized.");
  }
  const apiKey = Deno.env.get("SEMAPHORE_API_KEY");
  if (!apiKey) return json(200, { note: "Semaphore not configured" });
  const lowAt = Number(Deno.env.get("SEMAPHORE_LOW_CREDIT") ?? "1000");

  const result = await checkSemaphoreCredit(apiKey, Number.isFinite(lowAt) ? lowAt : 1000);
  if (result.kind === "low") {
    await db()`select core.ops_alert_raise('sms_credit_low', ${db().json({ balance: result.balance })})`;
  } else if (result.kind === "down") {
    await db()`select core.ops_alert_raise('sms_provider_down', ${db().json({ status: result.status })})`;
  }
  return json(200, { check: result.kind });
});
