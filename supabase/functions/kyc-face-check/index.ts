// POST /kyc-face-check — the signed-in person's newest ID photo against their
// newest live selfie (B365-082, D56). Answers {result}:
//   pass    KYC is done          staff   our staff look at it
//   reject  sent back, the reason is on the paper      none  nothing to check
//
// The faces are compared HERE, not on the phone, so a changed app can't send
// its own score. The rules are in SQL (core.kyc_save_face_check). The model
// files are in the private bucket kyc-engine (staging-db.yml, step kyc-engine).
// No picture and no face description is stored or logged.
import { createClient } from "npm:@supabase/supabase-js@2";
import { db } from "../_shared/db.ts";
import { corsHeaders, fail, json } from "../_shared/http.ts";
import { checkFaces, selfieFace } from "../_shared/face/check.ts";
import { FaceEngine, likeness } from "../_shared/face/engine.ts";
import { measureFaces } from "../_shared/face/measure.ts";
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
    self: Math.round(self * 1000) / 1000,
    open_ms: Math.round(opened - at),
    check_ms: Math.round(performance.now() - opened),
  });
}

/**
 * With a server key only: measures the k-th newest check again and adds the new
 * numbers to it. The result and the reasons stay. Answers numbers, no ids.
 */
async function again(k: number): Promise<Response> {
  const sql = db();
  const [row] = await sql`select c.id, c.result, c.score, i.storage_path as id_path, s.storage_path as selfie_path
    from kyc_private.face_checks c join core.kyc_documents i on i.id = c.id_doc join core.kyc_documents s on s.id = c.selfie_doc
    order by c.created_at desc offset ${k} limit 1`;
  if (!row) return json(200, { result: "none" });
  const [e, idBytes, selfieBytes] = await Promise.all([faceEngine(), file("kyc", row.id_path), file("kyc", row.selfie_path)]);
  const check = checkFaces(e, await open(idBytes), await open(selfieBytes));
  await sql`update kyc_private.face_checks set detail = ${sql.json(check)} where id = ${row.id}`;
  return json(200, { k, result: row.result, old_score: row.score, ...check });
}

/** With a server key only: why the k-th newest check scored as it did, and the same ID against check j. Numbers only. */
async function why(k: number, j: number): Promise<Response> {
  const sql = db();
  const rows = await sql`select i.storage_path as id_path, s.storage_path as selfie_path
    from kyc_private.face_checks c join core.kyc_documents i on i.id = c.id_doc join core.kyc_documents s on s.id = c.selfie_doc
    order by c.created_at desc limit 20`;
  if (!rows[k] || !rows[j]) return json(200, { result: "none" });
  const [e, a, b, c] = await Promise.all([
    faceEngine(), file("kyc", rows[k].id_path), file("kyc", rows[j].selfie_path), file("kyc", rows[j].id_path),
  ]);
  const first = async (bytes: Uint8Array<ArrayBuffer>) => {
    const p = await open(bytes);
    const f = e.find(p).toSorted((x, y) => y.w * y.h - x.w * x.h)[0];
    return f ? [e.describe(p, f)] : [];
  };
  const selfie = await open(b);
  const box = { x: 0, y: 0, w: selfie.width, h: selfie.height };
  const s = selfieFace(e, selfie) ?? e.find(selfie, 640, box)[0];
  const codes = [...(s ? [e.describe(selfie, s)] : []), ...(k === j ? [] : await first(c))];
  return json(200, { id: k, selfie_and_id_of: j, ...measureFaces(e, await open(a), codes) });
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
      const q = new URL(req.url).searchParams;
      const w = q.get("why");
      if (w !== null) return await why(parseInt(w) || 0, parseInt(q.get("with") ?? w) || 0);
      const k = q.get("again");
      return k === null ? await probe() : await again(Math.max(0, parseInt(k) || 0));
    }
    return fail(401, "no_session", "Please sign in again.");
  }

  try {
    const sql = db();
    const [{ task }] = await sql`select core.kyc_face_task(${user.id}::uuid) as task`;
    if (!task) return json(200, { result: "none" });
    const [e, idBytes, selfieBytes] = await Promise.all([
      faceEngine(),
      file("kyc", task.id_path),
      file("kyc", task.selfie_path),
    ]);
    const start = performance.now();
    const check = checkFaces(e, await open(idBytes), await open(selfieBytes));
    const [{ result }] = await sql`select core.kyc_save_face_check(${user.id}::uuid, ${task.id_doc}::uuid,
      ${task.selfie_doc}::uuid, ${sql.json(check)}) as result`;
    console.log(JSON.stringify({ result, ms: Math.round(performance.now() - start) }));
    return json(200, { result });
  } catch (e) {
    // The papers stay "waiting", so staff see them. The app can try again.
    console.error("kyc-face-check", e instanceof Error ? e.message : "failed");
    return fail(503, "check_unavailable", "We could not run the face check now. Our staff will check your papers.");
  }
});
