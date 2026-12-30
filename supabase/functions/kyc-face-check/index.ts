// POST /kyc-face-check — the signed-in person's newest ID photo against their
// newest live selfie (B365-082, D56). Answers {result}:
//   pass    KYC is done          staff   our staff look at it
//   reject  sent back, the reason is on the paper      none  nothing to check
//
// The faces are compared HERE, not on the phone, so a changed app can't send
// its own score. The rules are in SQL (core.kyc_save_face_check). The model
// files are in the private bucket kyc-engine (staging-db.yml, step kyc-engine).
// No picture and no face description is stored or logged.
//
// The body has the signed answer of Google or Apple about the phone (B365-089).
// It is optional: without it the result says so, and the check goes on.
import { createClient } from "npm:@supabase/supabase-js@2";
import { db } from "../_shared/db.ts";
import { corsHeaders, fail, json } from "../_shared/http.ts";
import { checkDevice, googleState } from "../_shared/device/check.ts";
import { checkFaces } from "../_shared/face/check.ts";
import { FaceEngine, likeness } from "../_shared/face/engine.ts";
import { open } from "../_shared/face/pictures.ts";

const url = Deno.env.get("SUPABASE_URL")!;
const options = { auth: { persistSession: false, autoRefreshToken: false } };
const admin = createClient(url, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, options);

async function file(bucket: string, path: string): Promise<Uint8Array<ArrayBuffer>> {
  const { data, error } = await admin.storage.from(bucket).download(path);
  if (error || !data) throw new Error(`no file in ${bucket}`);
  return new Uint8Array(await data.arrayBuffer());
}

// Kept while this instance lives, so the next check starts at once.
let engine: Promise<FaceEngine> | undefined;
function faceEngine(): Promise<FaceEngine> {
  engine ??= FaceEngine.open((name) => file("kyc-engine", name)).catch((e) => {
    engine = undefined;
    throw e;
  });
  return engine;
}

/** Only a server key can read the private bucket. Keys have more than one form, so comparing text is not enough. */
async function isServerKey(token: string): Promise<boolean> {
  const { data } = await createClient(url, token, options).storage.from("kyc-engine").list("", { limit: 1 });
  return !!data?.length;
}

/** After a deploy (staging-db.yml): the model files load, and a check fits in the time limit. */
async function probe(): Promise<Response> {
  const at = performance.now();
  const e = await faceEngine();
  const opened = performance.now();
  const p = { data: new Uint8Array(1650 * 1550 * 4).map((_, i) => (i * 7919) >> 5), width: 1650, height: 1550 };
  const faces = checkFaces(e, p, p);
  const face = { x: 0, y: 0, w: 300, h: 400, score: 1, points: [[90, 160], [210, 160], [150, 230], [100, 310], [200, 310]] as [number, number][] };
  const self = likeness(e.describe(p, face), e.describe(p, face));
  return json(200, {
    engine: faces.engine,
    google: await googleState(),
    apple_team: /^[A-Z0-9]{10}$/.test(Deno.env.get("APPLE_TEAM_ID") ?? ""),
    self: Math.round(self * 1000) / 1000,
    open_ms: Math.round(opened - at),
    check_ms: Math.round(performance.now() - opened),
  });
}

/**
 * With a server key only, after the engine changed: measures the k-th newest
 * check again. Nobody is passed or rejected by this. When the new score is no
 * longer a mismatch, the check becomes "staff", so an error of ours does not
 * count as a failed try. Answers numbers, no ids.
 */
async function again(k: number): Promise<Response> {
  const sql = db();
  const [row] = await sql`select c.id, c.result, c.score, i.storage_path as id_path, s.storage_path as selfie_path
    from kyc_private.face_checks c join core.kyc_documents i on i.id = c.id_doc join core.kyc_documents s on s.id = c.selfie_doc
    order by c.created_at desc offset ${k} limit 1`;
  if (!row) return json(200, { result: "none" });
  const [e, idBytes, selfieBytes] = await Promise.all([faceEngine(), file("kyc", row.id_path), file("kyc", row.selfie_path)]);
  const check = checkFaces(e, await open(idBytes), await open(selfieBytes));
  const [now] = await sql`update kyc_private.face_checks c set detail = ${sql.json(check)}::jsonb || jsonb_strip_nulls(jsonb_build_object('device', c.detail -> 'device')), score = ${check.score},
      result = case when c.result = 'reject' and c.reasons = '{mismatch}' and ${check.score}::real >= s.face_reject then 'staff' else c.result end,
      reasons = case when ${check.score}::real >= s.face_pass then array_remove(c.reasons, 'mismatch')
        when ${check.score}::real >= s.face_reject then array_replace(c.reasons, 'mismatch', 'score') else c.reasons end
    from core.kyc_auto_settings s where c.id = ${row.id} returning c.result, c.reasons`;
  return json(200, { k, was: row.result, ...now, old_score: row.score, ...check });
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return fail(405, "method_not_allowed", "Use POST.");
  const token = req.headers.get("Authorization")?.replace(/^Bearer\s+/i, "");
  if (!token) return fail(401, "no_session", "Please sign in again.");
  const { data, error } = await admin.auth.getUser(token);
  const user = data?.user;
  if (error || !user) {
    if (await isServerKey(token)) {
      const k = new URL(req.url).searchParams.get("again");
      return k === null ? await probe() : await again(Math.max(0, parseInt(k) || 0));
    }
    return fail(401, "no_session", "Please sign in again.");
  }

  try {
    const sql = db();
    const [{ task }] = await sql`select core.kyc_face_task(${user.id}::uuid) as task`;
    if (!task) return json(200, { result: "none" });
    const body = await req.json().catch(() => null);
    const [e, idBytes, selfieBytes, device] = await Promise.all([
      faceEngine(),
      file("kyc", task.id_path),
      file("kyc", task.selfie_path),
      checkDevice(body?.device, task.selfie_doc),
    ]);
    const start = performance.now();
    const check = { ...checkFaces(e, await open(idBytes), await open(selfieBytes)), device };
    const [{ result }] = await sql`select core.kyc_save_face_check(${user.id}::uuid, ${task.id_doc}::uuid,
      ${task.selfie_doc}::uuid, ${sql.json(check)}) as result`;
    console.log(JSON.stringify({ result, device, ms: Math.round(performance.now() - start) }));
    return json(200, { result });
  } catch (e) {
    // The papers stay "waiting", so staff see them. The app can try again.
    console.error("kyc-face-check", e instanceof Error ? e.message : "failed");
    return fail(503, "check_unavailable", "We could not run the face check now. Our staff will check your papers.");
  }
});
