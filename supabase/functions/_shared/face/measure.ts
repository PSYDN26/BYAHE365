// Numbers that show WHY a score is low: which faces are on the ID photo, their
// size, angle, blur and light. For the staging check only (server key).
import { type Face, type FaceEngine, likeness } from "./engine.ts";
import type { Box, Picture } from "./pictures.ts";

const r = (x: number) => Math.round(x * 1000) / 1000;

/** 80 x 80 grey copy of the face: blur, light, glare, contrast, color. */
function look(p: Picture, f: Box) {
  const n = 80, g = new Float64Array(n * n);
  let sum = 0, sq = 0, white = 0, color = 0;
  for (let y = 0; y < n; y++) {
    for (let x = 0; x < n; x++) {
      const px = Math.min(p.width - 1, Math.max(0, Math.round(f.x + (x + 0.5) / n * f.w)));
      const py = Math.min(p.height - 1, Math.max(0, Math.round(f.y + (y + 0.5) / n * f.h)));
      const o = (py * p.width + px) * 4, a = p.data[o], b = p.data[o + 1], c = p.data[o + 2];
      const v = 0.299 * a + 0.587 * b + 0.114 * c;
      g[y * n + x] = v;
      sum += v;
      sq += v * v;
      if (v > 245) white++;
      color += Math.max(a, b, c) - Math.min(a, b, c);
    }
  }
  let lap = 0;
  for (let y = 1; y < n - 1; y++) {
    for (let x = 1; x < n - 1; x++) {
      const i = y * n + x;
      lap += (g[i - 1] + g[i + 1] + g[i - n] + g[i + n] - 4 * g[i]) ** 2;
    }
  }
  const m = sum / (n * n);
  return {
    detail: Math.round(lap / (n * n)), light: Math.round(m), contrast: Math.round(Math.sqrt(sq / (n * n) - m * m)),
    glare: r(white / (n * n)), color: Math.round(color / (n * n)),
  };
}

export function measureFaces(e: FaceEngine, p: Picture, others: Float32Array[], side = 640) {
  const faces = e.find(p, side).slice(0, 6);
  return {
    size: [p.width, p.height],
    faces: faces.map((f: Face) => {
      const [a, b, nose] = f.points;
      const d = Math.hypot(b[0] - a[0], b[1] - a[1]);
      return {
        at: [f.x / p.width, f.y / p.height, f.w / p.width, f.h / p.height].map(r), px: Math.round(f.w), sure: r(f.score),
        tilt: Math.round(Math.atan2(b[1] - a[1], b[0] - a[0]) * 180 / Math.PI), eyes: Math.round(d),
        side: r(((nose[0] - a[0]) * (b[0] - a[0]) + (nose[1] - a[1]) * (b[1] - a[1])) / (d * d) - 0.5),
        ...look(p, f), like: others.map((c) => r(likeness(c, e.describe(p, f)))),
      };
    }),
  };
}
