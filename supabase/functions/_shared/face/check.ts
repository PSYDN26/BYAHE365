// One identity check: the ID photo against the live selfie. Returns numbers
// only. The rules (pass, staff, reject) are in SQL: core.kyc_save_face_check.
import { ENGINE, type Face, type FaceEngine, likeness } from "./engine.ts";
import type { Box, Picture } from "./pictures.ts";
import { average, EYES_FOLLOW, FACE_FOLLOWS, glint, type Look, readColors } from "./colors.ts";
import { bar, CLOSER, COLORS, FIRST, near, SHEET, TURN, wide } from "./sheet.ts";

export type FaceCheck = {
  engine: string;
  /** Likeness of the ID face and the selfie face. Null when one was not found. */
  score: number | null;
  id_face: boolean;
  /** Width of the face on the ID photo, in dots. Under about 80 the score is less sure. */
  id_face_px: number | null;
  /** Quarter turns to the right that made the ID face upright: 0 to 3. */
  id_turn: number | null;
  /** Second check: the ID face against two OTHER pictures of the live selfie. */
  id_closer: number | null;
  id_color: number | null;
  selfie_face: boolean;
  /** Lowest likeness between the pictures of the live selfie itself. */
  same: number | null;
  /** The turned picture really shows a turned head. */
  turned: boolean | null;
  /** The screen color on the skin and in the eyes; null = could not be seen. */
  color_face: number | null;
  color_eyes: number | null;
  face_follows: boolean;
  eyes_follow: boolean;
};

const biggest = (f: Face[]): Face | undefined => f.toSorted((a, b) => b.w * b.h - a.w * a.h)[0];
const only = (f: Face[]): Face | undefined => f.length === 1 ? f[0] : undefined;

/**
 * The face on the ID, and the ID photo turned so that the face is upright. An
 * ID can lie on its side or upside down in the photo. YuNet then often still
 * finds "a face", less sure and with eyes and mouth in the wrong places, and
 * the likeness is worthless (B365-085: real owners got 0.10 to 0.24). So look
 * in all 4 directions and take the surest one, not the first one.
 */
export function idFaceOf(e: FaceEngine, id: Picture): { picture: Picture; face: Face | undefined; turn: number } {
  let best = { picture: id, face: undefined as Face | undefined, turn: 0 };
  let picture = id;
  for (let turn = 0; turn < 4; turn++) {
    if (turn) picture = quarterTurn(picture);
    // The biggest face: many IDs have a second, small one.
    const face = biggest(e.find(picture));
    if (face && (!best.face || upright(face) > upright(best.face))) best = { picture, face, turn };
  }
  return best;
}

/** How sure the face is, less when the eyes are not level or the nose is not between them. */
const upright = (f: Face): number => {
  const [l, r] = f.points;
  const tilt = Math.abs(Math.atan2(r[1] - l[1], r[0] - l[0]));
  return f.score - Math.max(0, tilt - 0.35) * 0.5 - Math.max(0, Math.abs(side(f)) - 0.15);
};

/** The face in the first picture of the live selfie. */
export function selfieFace(e: FaceEngine, selfie: Picture): Face | undefined {
  const k = selfie.width / SHEET.w;
  return e.find(selfie, 480, { x: FIRST.x * k, y: FIRST.y * k, w: FIRST.w * k, h: FIRST.h * k })[0];
}

export function checkFaces(e: FaceEngine, id: Picture, selfie: Picture): FaceCheck {
  const sheet = Math.abs(selfie.width / selfie.height - SHEET.w / SHEET.h) < 0.01 && selfie.width >= 1200;
  const k = selfie.width / SHEET.w;
  const at = (b: Box): Box => sheet ? { x: b.x * k, y: b.y * k, w: b.w * k, h: b.h * k } : b;
  const whole: Box = { x: 0, y: 0, w: selfie.width, h: selfie.height };

  const found = idFaceOf(e, id);
  const idPic = found.picture;
  let idFace = found.face;
  // Under 36 dots wide there is too little of the face to compare.
  if (idFace && idFace.w < 36) idFace = undefined;

  const first = only(e.find(selfie, 480, sheet ? at(FIRST) : whole));
  const firstCode = first && e.describe(selfie, first);
  const idCode = idFace && firstCode && e.describe(idPic, idFace);
  const score = idCode && firstCode ? likeness(idCode, firstCode) : null;

  const out: FaceCheck = {
    engine: ENGINE,
    score,
    id_face: !!idFace,
    id_face_px: idFace ? Math.round(idFace.w) : null,
    id_turn: idFace ? found.turn : null,
    id_closer: null,
    id_color: null,
    selfie_face: !!first,
    same: null,
    turned: null,
    color_face: null,
    color_eyes: null,
    face_follows: false,
    eyes_follow: false,
  };
  if (!sheet || !firstCode) return out;

  const closer = only(e.find(selfie, 320, at(CLOSER)));
  const turned = only(e.find(selfie, 320, at(TURN)));
  out.turned = turned ? Math.abs(side(turned)) > 0.18 : null;

  const looks: Look[] = [];
  let colorFace: Face | undefined;
  for (let i = 0; i < COLORS; i++) {
    const c = average(selfie, inner(at(bar(i))));
    const top = Math.max(...c);
    if (Math.min(...c) > 0.5 * top) continue; // white: no picture
    const w = only(e.find(selfie, 300, at(wide(i))));
    const n = only(e.find(selfie, 320, at(near(i))));
    if (!w || !n) continue;
    colorFace = n;
    const dist = Math.hypot(n.points[1][0] - n.points[0][0], n.points[1][1] - n.points[0][1]);
    looks.push({
      channel: c.indexOf(top),
      face: average(selfie, { x: n.x + n.w * 0.2, y: n.y + n.h * 0.15, w: n.w * 0.6, h: n.h * 0.7 }),
      back: background(selfie, at(wide(i)), w),
      eyes: [0, 1].map((q) => glint(selfie, n.points[q][0], n.points[q][1], dist * 0.14)),
    });
  }
  if (looks.length === COLORS) {
    const r = readColors(looks);
    out.color_face = r.face;
    out.color_eyes = r.eyes;
    out.face_follows = r.face !== null && r.face >= FACE_FOLLOWS;
    out.eyes_follow = r.eyes !== null && r.eyes >= EYES_FOLLOW;
  }
  const closerCode = closer && e.describe(selfie, closer);
  const colorCode = colorFace && e.describe(selfie, colorFace);
  if (closerCode && colorCode) out.same = Math.min(likeness(firstCode, closerCode), likeness(firstCode, colorCode));
  if (idCode && closerCode) out.id_closer = likeness(idCode, closerCode);
  if (idCode && colorCode) out.id_color = likeness(idCode, colorCode);
  return out;
}

/** 0 = looks straight; the nose goes towards one eye when the head turns. */
function side(f: Face): number {
  const [l, r, n] = f.points;
  const d = Math.max(1, Math.hypot(r[0] - l[0], r[1] - l[1]));
  return ((n[0] - l[0]) * (r[0] - l[0]) + (n[1] - l[1]) * (r[1] - l[1])) / (d * d) - 0.5;
}

/** The picture without the person: hair, neck and shoulders are left out too. */
function background(p: Picture, box: Box, f: Face): [number, number, number] | null {
  const x0 = f.x - f.w * 0.5, x1 = f.x + f.w * 1.5;
  const bottom = Math.min(box.y + box.h, f.y + f.h * 0.9);
  const areas: Box[] = [
    { x: box.x, y: box.y, w: x0 - box.x, h: bottom - box.y },
    { x: x1, y: box.y, w: box.x + box.w - x1, h: bottom - box.y },
    { x: box.x, y: box.y, w: box.w, h: f.y - f.h * 0.4 - box.y },
  ].filter((a) => a.w > 8 && a.h > 8);
  const size = areas.reduce((s, a) => s + a.w * a.h, 0);
  if (size < box.w * box.h * 0.05) return null;
  const sum: [number, number, number] = [0, 0, 0];
  for (const a of areas) average(p, a).forEach((v, i) => sum[i] += v * a.w * a.h / size);
  return sum;
}

const inner = (b: Box): Box => ({ x: b.x + b.w * 0.25, y: b.y + b.h * 0.25, w: b.w * 0.5, h: b.h * 0.5 });

function quarterTurn(p: Picture): Picture {
  const from = new Uint32Array(p.data.buffer, p.data.byteOffset, p.width * p.height);
  const to = new Uint32Array(from.length);
  for (let y = 0; y < p.height; y++) {
    for (let x = 0; x < p.width; x++) to[x * p.height + p.height - 1 - y] = from[y * p.width + x];
  }
  return { data: new Uint8Array(to.buffer), width: p.height, height: p.width };
}
