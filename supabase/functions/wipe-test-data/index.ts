// Staging only (B365-088): the super admin empties the test data.
// POST { action: "preview" } -> { accounts, staff, stores, orders, files }
// POST { action: "wipe", confirm: "WIPE STAGING" } -> the same counts, plus
//   files_left (over 0 = press again; the wipe is safe to repeat).
// Never deployed to production (prod-db.yml), refused here on any other
// project, and refused again by core.wipe_test_data.
import { db } from "../_shared/db.ts";
import { fail, json } from "../_shared/http.ts";
import { stagingAdmin } from "../_shared/staging_admin.ts";
import { CONFIRM, fileGroups } from "../_shared/wipe.ts";

Deno.serve(async (req) => {
  const who = await stagingAdmin(req);
  if (who instanceof Response) return who;
  const { admin, userId } = who;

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
