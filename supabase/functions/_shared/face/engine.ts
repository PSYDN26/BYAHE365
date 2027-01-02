// Finds faces (YuNet, MIT) and compares them (SFace, Apache-2.0) inside an Edge
// Function, with our own small runner (tools/face-engine). The model files are
// in the private Storage bucket kyc-engine and are checked by hash.
import engineWasm from "./engine_wasm.ts";
import { type Box, fromBase64, type Picture, shrink } from "./pictures.ts";

export const ENGINE = "yunet-2023mar+sface-2021dec-w8";
export const MODELS = {
  "yunet.bin": "8859114aeaa2df0f053dc595143afba63383cca3690a7da8a4b66e071381eeff",
  "sface.bin": "ac8da1d013f51bc0122ae0b488d1f17e1bbcf98a6e4699401a32e46e039a8068",
} as const;
export type ModelName = keyof typeof MODELS;

type Point = [number, number];
/** points: the eye on the left of the picture, the right one, nose, mouth left and right. */
export type Face = Box & { score: number; points: Point[] };

type Exports = {
  memory: WebAssembly.Memory;
  alloc(n: number): number;
  mark(): number;
  release(m: number): void;
  prepare(model: number): number;
  run(model: number, packed: number, input: number, w: number, h: number): number;
};

export class FaceEngine {
  private constructor(
    private readonly x: Exports,
    private readonly yunet: [number, number],
    private readonly sface: [number, number],
  ) {}

  /** [load] gives the bytes of a model file. */
  static async open(load: (name: ModelName) => Promise<Uint8Array<ArrayBuffer>>): Promise<FaceEngine> {
    const { instance } = await WebAssembly.instantiate(fromBase64(engineWasm), {});
    const x = instance.exports as unknown as Exports;
    const put = async (name: ModelName): Promise<[number, number]> => {
      const bytes = await load(name);
      const hash = new Uint8Array(await crypto.subtle.digest("SHA-256", bytes));
      if ([...hash].map((b) => b.toString(16).padStart(2, "0")).join("") !== MODELS[name]) {
        throw new Error(`wrong model file ${name}`);
      }
      const at = x.alloc(bytes.length);
      new Uint8Array(x.memory.buffer).set(bytes, at);
      return [at, x.prepare(at)];
    };
    return new FaceEngine(x, await put("yunet.bin"), await put("sface.bin"));
  }

  private run<T>(model: [number, number], w: number, h: number, fill: (input: Float32Array) => void,
    read: (outs: { h: number; w: number; c: number; d: Float32Array }[]) => T, count: number): T {
    const keep = this.x.mark();
    try {
      const input = this.x.alloc(w * h * 12);
      const view = new Float32Array(this.x.memory.buffer, input, w * h * 3);
      view.fill(0);
      fill(view);
      const at = this.x.run(model[0], model[1], input, w, h);
      const t = new Int32Array(this.x.memory.buffer, at, count * 4);
      const outs = [];
      for (let i = 0; i < count; i++) {
        const [oh, ow, c, d] = t.subarray(i * 4, i * 4 + 4);
        outs.push({ h: oh, w: ow, c, d: new Float32Array(this.x.memory.buffer, d, oh * ow * c) });
      }
      return read(outs);
    } finally {
      this.x.release(keep);
    }
  }

  /** All faces in the picture, best first. [side] = long side for the search. */
  find(p: Picture, side = 640, box: Box = { x: 0, y: 0, w: p.width, h: p.height }): Face[] {
    const scale = Math.min(1, side / Math.max(box.w, box.h));
    const w = Math.max(1, Math.round(box.w * scale)), h = Math.max(1, Math.round(box.h * scale));
    const pw = Math.ceil(w / 32) * 32, ph = Math.ceil(h / 32) * 32;
    const kx = box.w / w, ky = box.h / h;
    return this.run(this.yunet, pw, ph, (i) => shrink(p, box, w, h, i, pw), (o) => {
      const faces: Face[] = [];
      [8, 16, 32].forEach((stride, l) => {
        const cls = o[l], obj = o[3 + l], bbox = o[6 + l], kps = o[9 + l];
        for (let i = 0; i < cls.d.length; i++) {
          const score = Math.sqrt(sigmoid(cls.d[i]) * sigmoid(obj.d[i]));
          if (score < 0.7) continue;
          const gx = i % cls.w, gy = Math.floor(i / cls.w);
          const cx = (gx + bbox.d[i * 4]) * stride, cy = (gy + bbox.d[i * 4 + 1]) * stride;
          const bw = Math.exp(bbox.d[i * 4 + 2]) * stride, bh = Math.exp(bbox.d[i * 4 + 3]) * stride;
          const points: Point[] = [];
          for (let k = 0; k < 5; k++) {
            points.push([
              box.x + (gx + kps.d[i * 10 + k * 2]) * stride * kx,
              box.y + (gy + kps.d[i * 10 + k * 2 + 1]) * stride * ky,
            ]);
          }
          faces.push({
            x: box.x + (cx - bw / 2) * kx, y: box.y + (cy - bh / 2) * ky, w: bw * kx, h: bh * ky, score, points,
          });
        }
      });
      faces.sort((a, b) => b.score - a.score);
      const kept: Face[] = [];
      for (const f of faces) if (kept.every((k) => overlap(k, f) < 0.3)) kept.push(f);
      return kept;
    }, 12);
  }

  /** 128 numbers of one face. Used for one comparison and never stored. */
  describe(p: Picture, f: Face): Float32Array {
    const v = this.run(this.sface, 112, 112, (i) => align(p, f, i), (o) => o[0].d.slice(), 1);
    const len = Math.hypot(...v) || 1;
    return v.map((x) => x / len);
  }
}

/** 1 = the same picture; different people are mostly under 0.36. */
export function likeness(a: Float32Array, b: Float32Array): number {
  let s = 0;
  for (let i = 0; i < a.length; i++) s += a[i] * b[i];
  return s;
}

const sigmoid = (x: number) => 1 / (1 + Math.exp(-x));

function overlap(a: Box, b: Box): number {
  const w = Math.min(a.x + a.w, b.x + b.w) - Math.max(a.x, b.x);
  const h = Math.min(a.y + a.h, b.y + b.h) - Math.max(a.y, b.y);
  if (w <= 0 || h <= 0) return 0;
  return w * h / (a.w * a.h + b.w * b.h - w * h);
}

// Where the five points must be in the 112 x 112 picture that SFace reads.
const TARGET: Point[] = [[38.2946, 51.6963], [73.5318, 51.5014], [56.0252, 71.7366], [41.5493, 92.3655], [
  70.7299, 92.2041,
]];

/** Turns, moves and scales the face to TARGET (least squares), RGB scaled as in training. */
function align(p: Picture, f: Face, out: Float32Array): void {
  const mean = (q: Point[], k: 0 | 1) => q.reduce((s, x) => s + x[k], 0) / q.length;
  const sx = mean(f.points, 0), sy = mean(f.points, 1), tx = mean(TARGET, 0), ty = mean(TARGET, 1);
  let a = 0, b = 0, n = 0;
  for (let i = 0; i < 5; i++) {
    const x = TARGET[i][0] - tx, y = TARGET[i][1] - ty, u = f.points[i][0] - sx, v = f.points[i][1] - sy;
    a += u * x + v * y;
    b += u * y - v * x;
    n += u * u + v * v;
  }
  a /= n;
  b /= n;
  // From the 112 x 112 picture back to the photo.
  const d = a * a + b * b, ia = a / d, ib = b / d;
  const step = Math.sqrt(ia * ia + ib * ib);
  const m = Math.max(1, Math.min(6, Math.round(step))); // average m x m dots when the photo is bigger
  for (let y = 0; y < 112; y++) {
    for (let x = 0; x < 112; x++) {
      let r = 0, g = 0, bl = 0;
      for (let j = 0; j < m; j++) {
        for (let i = 0; i < m; i++) {
          const dx = x + (i + 0.5) / m - 0.5 - tx, dy = y + (j + 0.5) / m - 0.5 - ty;
          const u = ia * dx + ib * dy + sx, v = -ib * dx + ia * dy + sy;
          const x0 = Math.floor(u), y0 = Math.floor(v), fx = u - x0, fy = v - y0;
          for (let q = 0; q < 4; q++) {
            const px = x0 + (q & 1), py = y0 + (q >> 1);
            if (px < 0 || py < 0 || px >= p.width || py >= p.height) continue;
            const wgt = ((q & 1) ? fx : 1 - fx) * ((q >> 1) ? fy : 1 - fy);
            const o = (py * p.width + px) * 4;
            r += p.data[o] * wgt;
            g += p.data[o + 1] * wgt;
            bl += p.data[o + 2] * wgt;
          }
        }
      }
      const o = (y * 112 + x) * 3, s = 1 / (m * m * 128);
      out[o] = r * s - 127.5 / 128;
      out[o + 1] = g * s - 127.5 / 128;
      out[o + 2] = bl * s - 127.5 / 128;
    }
  }
}

