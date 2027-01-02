// POST /notify-send — called by pg_cron every minute, and at once for calls and
// loud alerts (trigger notification_outbox_send_now); x-cron-secret header.
// Claims pending notifications, sends them with FCM, marks them sent and
// deletes dead tokens. With no FIREBASE_SERVICE_ACCOUNT it does nothing.
// Secrets: CRON_SECRET, FIREBASE_SERVICE_ACCOUNT.
import { db } from "../_shared/db.ts";
import { ringSeconds, sendPush, serviceAccount } from "../_shared/fcm.ts";
import { fail, json } from "../_shared/http.ts";

function sameSecret(a: string, b: string): boolean {
  if (a.length !== b.length) return false;
  let diff = 0;
  for (let i = 0; i < a.length; i++) diff |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return diff === 0;
}

Deno.serve(async (req) => {
  if (req.method !== "POST") return fail(405, "method_not_allowed", "Use POST.");
  const secret = Deno.env.get("CRON_SECRET") ?? "";
  if (!secret || !sameSecret(req.headers.get("x-cron-secret") ?? "", secret)) {
    return fail(401, "unauthorized", "Unauthorized.");
  }
  const sa = serviceAccount();
  if (!sa) return json(200, { sent: 0, note: "FCM not configured" });

  const sql = db();
  const rows = await sql`select id, title, body, data, channel, tokens from core.claim_notifications(200)`;
  let sent = 0;
  const done: number[] = [];
  const dead: string[] = [];
  for (const r of rows) {
    const data: Record<string, string> = {};
    for (const [k, v] of Object.entries(r.data ?? {})) data[k] = String(v);
    data.channel = r.channel;
    if (!r.tokens?.length || (data.type === "call" && ringSeconds(data) === 0)) {
      done.push(r.id); // nobody to tell, or the call is over
      continue;
    }
    let ok = false;
    for (const token of r.tokens as string[]) {
      try {
        const out = await sendPush(sa, {
          token, title: r.title, body: r.body, data, alert: r.channel === "alert", collapse: data.collapse,
        });
        if (out === "ok") ok = true;
        if (out === "dead") dead.push(token);
      } catch (e) {
        console.error("push failed", e instanceof Error ? e.message : e);
      }
    }
    if (ok || r.tokens.every((t: string) => dead.includes(t))) {
      done.push(r.id);
      if (ok) sent++;
    }
  }
  if (done.length) await sql`update core.notification_outbox set sent_at = now(), locked_until = null where id = any(${done})`;
  if (dead.length) await sql`delete from core.device_tokens where token = any(${dead})`;
  return json(200, { claimed: rows.length, sent, dead: dead.length });
});
