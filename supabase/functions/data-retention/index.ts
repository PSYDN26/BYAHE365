// POST /data-retention: pg_cron calls this once a day (x-cron-secret header).
// Runs the SQL clean-up (core.run_retention), then does what SQL cannot:
// removes the queued files through the Storage API and soft-deletes the
// sign-in of erased accounts (GoTrue clears the number and email; the row
// stays so that old orders keep a valid customer or rider).
import { createClient } from "npm:@supabase/supabase-js@2";
import { db } from "../_shared/db.ts";
import { fail, json } from "../_shared/http.ts";
import { sameSecret } from "../_shared/otp_guard.ts";

const BATCH = 100;
const MAX_BATCHES = 50;

Deno.serve(async (req) => {
  if (req.method !== "POST") return fail(405, "method_not_allowed", "Use POST.");
  const secret = Deno.env.get("CRON_SECRET") ?? "";
  if (!secret || !sameSecret(req.headers.get("x-cron-secret") ?? "", secret)) {
    return fail(401, "unauthorized", "Unauthorized.");
  }
  const admin = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, {
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const sql = db();
  const failures: string[] = [];

  let rows: unknown = null;
  try {
    [{ rows }] = await sql`select core.run_retention() as rows`;
  } catch (e) {
    failures.push(`sql: ${(e as Error).message}`);
  }

  let signIns = 0;
  const people = await sql`select distinct user_id from core.account_deletions
    where scope = 'account' and erased_at is not null and auth_deleted_at is null limit 500`;
  for (const { user_id } of people) {
    const { error } = await admin.auth.admin.deleteUser(user_id, true);
    if (error && error.status !== 404) {
      failures.push(`sign-in: ${error.message}`);
      continue;
    }
    await sql`update core.account_deletions set auth_deleted_at = now()
      where user_id = ${user_id} and scope = 'account' and erased_at is not null`;
    signIns++;
  }

  // A file leaves the queue only after Storage removed it.
  let files = 0;
  const buckets = await sql`select distinct bucket from core.erase_files`;
  for (const { bucket } of buckets) {
    for (let i = 0; i < MAX_BATCHES; i++) {
      const batch = await sql`select path from core.erase_files where bucket = ${bucket} order by created_at, path limit ${BATCH}`;
      if (batch.length === 0) break;
      const paths = batch.map((f) => f.path as string);
      const { error } = await admin.storage.from(bucket).remove(paths);
      if (error) {
        failures.push(`files in ${bucket}: ${error.message}`);
        break;
      }
      await sql`delete from core.erase_files where bucket = ${bucket} and path in ${sql(paths)}`;
      files += paths.length;
    }
  }

  if (failures.length > 0) console.error(`data-retention: ${failures.join("; ")}`);
  return json(failures.length > 0 ? 500 : 200, { rows, sign_ins: signIns, files, failures: failures.length });
});
