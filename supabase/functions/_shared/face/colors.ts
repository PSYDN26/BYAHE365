// Did the light of the screen really fall on this face?
//
// The app fills the whole screen with red, green or blue, four times in a
// random order. On a real face the skin takes that color a little, more than
// the background does, and a small colored dot shows in the eyes (the cornea
// mirrors the screen). A recorded video or a virtual camera does not know the
// order, so its face stays the same or changes at the wrong time.
import type { Box, Picture } from "./pictures.ts";

export type Rgb = [number, number, number];
/** One picture under one screen color. channel: 0 red, 1 green, 2 blue. */
export type Look = { channel: number; face: Rgb; back: Rgb | null; eyes: Rgb[] };

/** Average color of a part of the picture, as light (gamma removed). */
export function average(p: Picture, box: Box, skip?: Box): Rgb {
  let r = 0, g = 0, b = 0, n = 0;
  const x1 = Math.min(p.width, box.x + box.w), y1 = Math.min(p.height, box.y + box.h);
  for (let y = Math.max(0, Math.round(box.y)); y < y1; y += 2) {
    for (let x = Math.max(0, Math.round(box.x)); x < x1; x += 2) {
      if (skip && x > skip.x && x < skip.x + skip.w && y > skip.y && y < skip.y + skip.h) continue;
      const o = (y * p.width + x) * 4;
      r += LIGHT[p.data[o]];
      g += LIGHT[p.data[o + 1]];
      b += LIGHT[p.data[o + 2]];
      n++;
    }
  }
  return n ? [r / n, g / n, b / n] : [0, 0, 0];
}

/** Color of the bright dot in one eye, without the eye around it. */
export function glint(p: Picture, x: number, y: number, radius: number): Rgb {
  const dots: Rgb[] = [];
  for (let v = Math.max(0, Math.round(y - radius)); v <= Math.min(p.height - 1, y + radius); v++) {
    for (let u = Math.max(0, Math.round(x - radius)); u <= Math.min(p.width - 1, x + radius); u++) {
      if ((u - x) ** 2 + (v - y) ** 2 > radius * radius) continue;
      const o = (v * p.width + u) * 4;
      dots.push([LIGHT[p.data[o]], LIGHT[p.data[o + 1]], LIGHT[p.data[o + 2]]]);
    }
  }
  if (dots.length < 20) return [0, 0, 0];
  const out: Rgb = [0, 0, 0];
  for (const k of [0, 1, 2] as const) {
    // Per color, so that a pure blue dot counts as much as a green one.
    const v = dots.map((d) => d[k]).sort((a, b) => a - b);
    const topN = Math.max(3, Math.round(v.length * 0.04));
    const bright = v.slice(-topN).reduce((s, q) => s + q, 0) / topN;
    out[k] = Math.max(0, bright - v[v.length >> 1]);
  }
  return out;
}

const LIGHT = new Float32Array(256).map((_, i) => (i / 255) ** 2.2);

/** The part of each color, on a scale where a small tint is a small number. */
function tint(c: Rgb): Rgb {
  const l = c.map((v) => Math.log(v + 0.002));
  const m = (l[0] + l[1] + l[2]) / 3;
  return [l[0] - m, l[1] - m, l[2] - m];
}

/**
 * How much each screen color shows, the weakest of the three. 0 or less = the
 * face did not follow. Null = not all three colors were seen.
 */
export function follows(looks: { channel: number; tint: Rgb }[]): number | null {
  const mean = [0, 1, 2].map((c) => {
    const l = looks.filter((q) => q.channel === c);
    return l.length ? [0, 1, 2].map((k) => l.reduce((s, q) => s + q.tint[k], 0) / l.length) : null;
  });
  if (mean.some((m) => !m)) return null;
  let low = Infinity;
  for (let c = 0; c < 3; c++) {
    const others = [0, 1, 2].filter((o) => o !== c);
    low = Math.min(low, mean[c]![c] - Math.max(...others.map((o) => mean[o]![c])));
  }
  // The color that came twice must look the same both times.
  for (let c = 0; c < 3; c++) {
    const l = looks.filter((q) => q.channel === c);
    for (const a of l) low = Math.min(low, a.tint[c] - Math.max(...looks.filter((q) => q.channel !== c).map((q) => q.tint[c])));
  }
  return low;
}

export function readColors(looks: Look[]): { face: number | null; eyes: number | null } {
  const skin = follows(looks.map((l) => ({ channel: l.channel, tint: tint(l.face) })));
  // The camera corrects colors for the whole picture; against the background
  // that correction falls away.
  const withBack = looks.every((l) => l.back)
    ? follows(looks.map((l) => {
      const f = tint(l.face), b = tint(l.back!);
      return { channel: l.channel, tint: [f[0] - b[0], f[1] - b[1], f[2] - b[2]] as Rgb };
    }))
    : null;
  const face = skin === null ? null : Math.max(skin, withBack ?? -Infinity);
  const eye = (i: number) =>
    looks.every((l) => l.eyes[i] && Math.max(...l.eyes[i]) > 0.004)
      ? follows(looks.map((l) => ({ channel: l.channel, tint: tint(l.eyes[i]) })))
      : null;
  const both = [eye(0), eye(1)].filter((v): v is number => v !== null);
  return { face, eyes: both.length ? Math.max(...both) : null };
}

/** First guesses, to be tuned on real phones (M-94). The raw numbers are kept. */
export const FACE_FOLLOWS = 0.03;
export const EYES_FOLLOW = 0.05;
