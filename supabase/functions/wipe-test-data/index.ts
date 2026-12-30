// Staging only (B365-088): the super admin empties the test data.
// POST { action: "preview" } -> { accounts, staff, stores, orders, files }
// POST { action: "wipe", confirm: "WIPE STAGING" } -> the same counts, plus
//   files_left (over 0 = press again; the wipe is safe to repeat).
// Never deployed to production (prod-db.yml), refused here on any other
// project, and refused again by core.wipe_test_data.
import { createClient } from "npm:@supabase/supabase-js@2";
import { db } from "../_shared/db.ts";
import { corsHeaders, fail, json } from "../_shared/http.ts";
import { CONFIRM, fileGroups, isStaging } from "../_shared/wipe.ts";

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return fail(405, "method_not_allowed", "Use POST.");
  const url = Deno.env.get("SUPABASE_URL");
  if (!isStaging(url)) return fail(403, "not_staging", "This works on staging only.");

  const token = req.headers.get("Authorization")?.replace(/^Bearer\s+/i, "");
  if (!token) return fail(401, "no_session", "Please sign in again.");
  const admin = createClient(url!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, {
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const { data } = await admin.auth.getUser(token);
  const userId = data?.user?.id;
  if (!userId) return fail(401, "no_session", "Please sign in again.");
  const [p] = await db()<{ role: string; status: string }[]>`
    select role::text, status::text from core.profiles where id = ${userId}::uuid`;
  if (p?.role !== "super_admin" || p.status !== "active") return fail(403, "not_allowed", "Only the super admin can do this.");

  const body = await req.json().catch(() => ({}));
  try {
    if (body?.action === "preview") {
      const [r] = await db()<{ j: Record<string, number> }[]>`select core.wipe_preview() as j`;
      return json(200, r.j);
    }
    if (body?.action !== "wipe") return fail(400, "bad_action", "Unknown action.");
    if (body.confirm !== CONFIRM) return fail(400, "not_confirmed", `Type ${CONFIRM} to confirm.`);

    const [r] = await db()<{ j: Record<string, number> }[]>`
      select core.wipe_test_data(${userId}::uuid, ${body.confirm}) as j`;
    // The records are gone now. Files go through the Storage API, so the stored
    // file goes too and not only its row.
    for (const g of fileGroups([...await db()<{ bucket: string; path: string }[]>`select bucket, path from core.wipe_files()`])) {
      const { error } = await admin.storage.from(g.bucket).remove(g.paths);
      if (error) console.error(`wipe-test-data: ${g.bucket}: ${error.message}`);
    }
    const [left] = await db()<{ n: number }[]>`select count(*)::int as n from core.wipe_files()`;
    return json(200, { ...r.j, files_left: left.n });
  } catch (e) {
    console.error(`wipe-test-data: ${(e as Error).message}`);
    return fail(500, "wipe_failed", "The wipe did not finish. Please try again.");
  }
});
