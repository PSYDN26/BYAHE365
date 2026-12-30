import { assert, assertAlmostEquals, assertEquals, assertRejects } from "jsr:@std/assert@1";
import { fromBase64, open, type Picture, shrink } from "./pictures.ts";
import { EYES_FOLLOW, FACE_FOLLOWS, glint, type Look, readColors, type Rgb } from "./colors.ts";
import engineWasm from "./engine_wasm.ts";

const skin: Rgb = [0.35, 0.2, 0.13];
/** A face lit by the screen: [share] of the light comes from it. */
const lit = (channel: number, share: number): Rgb =>
  skin.map((v, k) => v * (1 - share + (k === channel ? share : 0.05 * share))) as Rgb;
const look = (shown: number, real: number, share: number, eye = share): Look => ({
  channel: shown,
  face: lit(real, share),
  back: [0.3, 0.3, 0.3],
  eyes: [0, 1].map(() => [0, 1, 2].map((k) => 0.02 + (k === real ? eye : 0)) as Rgb),
});

Deno.test("a face that takes the screen colors is seen", () => {
  const r = readColors([look(0, 0, 0.2), look(1, 1, 0.2), look(2, 2, 0.2), look(1, 1, 0.2)]);
  assert(r.face! > FACE_FOLLOWS && r.eyes! > EYES_FOLLOW, JSON.stringify(r));
});

Deno.test("a face that never changes, or changes at the wrong time, is not", () => {
  const same = readColors([look(0, 0, 0), look(1, 1, 0), look(2, 2, 0), look(1, 1, 0)]);
  assert(same.face! < FACE_FOLLOWS && same.eyes! < EYES_FOLLOW, JSON.stringify(same));
  // A video made for red, green, blue, green, while the screen showed another order.
  const wrong = readColors([look(1, 0, 0.2), look(0, 1, 0.2), look(2, 2, 0.2), look(0, 1, 0.2)]);
  assert(wrong.face! < 0, JSON.stringify(wrong));
  // The color that comes twice must show both times.
  const once = readColors([look(0, 0, 0.2), look(1, 1, 0.2), look(2, 2, 0.2), look(1, 0, 0.2)]);
  assert(once.face! < 0, JSON.stringify(once));
});

Deno.test("a camera that corrects its colors does not hide the light", () => {
  // The camera turns the whole picture back to grey; the background shows by how much.
  const fixed = [0, 1, 2, 0].map((c) => {
    const l = look(c, c, 0.2);
    const k = [0, 1, 2].map((q) => q === c ? 0.8 : 1.05);
    return { ...l, face: l.face.map((v, q) => v * k[q]) as Rgb, back: l.back!.map((v, q) => v * k[q]) as Rgb };
  });
  assert(readColors(fixed).face! > FACE_FOLLOWS);
});

Deno.test("missing colors give no answer", () => {
  assertEquals(readColors([look(0, 0, 0.2), look(1, 1, 0.2)]).face, null);
  const dark = [0, 1, 2, 1].map((c) => ({ ...look(c, c, 0.2), eyes: [[0, 0, 0], [0, 0, 0]] as Rgb[] }));
  assertEquals(readColors(dark).eyes, null);
});

const flat = (w: number, h: number, c: number[]): Picture => {
  const data = new Uint8Array(w * h * 4);
  for (let i = 0; i < data.length; i += 4) data.set([...c, 255], i);
  return { data, width: w, height: h };
};

Deno.test("the bright dot in an eye keeps its color", () => {
  const p = flat(40, 40, [40, 30, 25]);
  for (const [x, y] of [[20, 20], [21, 20], [20, 21], [21, 21]]) p.data.set([60, 80, 255], (y * 40 + x) * 4);
  const g = glint(p, 20, 20, 8);
  assert(g[2] > 0.3 && g[2] > g[0] * 5, String(g));
  assertEquals(glint(flat(40, 40, [40, 30, 25]), 20, 20, 8), [0, 0, 0]);
});

Deno.test("shrink cuts, averages and turns RGB to BGR", () => {
  const p = flat(8, 8, [200, 100, 50]);
  const out = new Float32Array(2 * 2 * 3);
  shrink(p, { x: 2, y: 2, w: 4, h: 4 }, 2, 2, out);
  assertEquals([...out.slice(0, 3)], [50, 100, 200]);
});

Deno.test("only WebP and JPEG are opened, and no giant pictures", async () => {
  await assertRejects(() => open(new Uint8Array(100)), Error, "unknown_picture");
  // A WebP that says it is 16000 x 16000.
  const big = new Uint8Array(64);
  big.set(new TextEncoder().encode("RIFF"), 0);
  big.set(new TextEncoder().encode("WEBPVP8X"), 8);
  big.set([0x7f, 0x3e, 0, 0x7f, 0x3e, 0], 24);
  await assertRejects(() => open(big), Error, "picture_too_big");
});

// One layer by hand: the runner must give the same as plain math.
Deno.test("the small network runner calculates a layer right", async () => {
  const { instance } = await WebAssembly.instantiate(fromBase64(engineWasm), {});
  // deno-lint-ignore no-explicit-any
  const x = instance.exports as any;
  const cin = 3, cout = 10; // 10 is not a multiple of 8 on purpose
  const w = Array.from({ length: cin * cout }, (_, i) => Math.sin(i + 1));
  const bias = Array.from({ length: cout }, (_, i) => i / 10);
  const head = 16 + 64 + 48, model = new ArrayBuffer(head + (w.length + cout) * 4);
  new Int32Array(model, 0, 32).set([0x46414345, 1, 2, 1, 1, ...Array(15).fill(0),
    3, 0, 0, 1, cin, cout, 1, 1, head, 0, head + w.length * 4, 0]);
  new Float32Array(model, head).set([...w, ...bias]);
  const at = x.alloc(model.byteLength);
  new Uint8Array(x.memory.buffer).set(new Uint8Array(model), at);
  const packed = x.prepare(at);
  const input = Array.from({ length: 5 * cin }, (_, i) => Math.cos(i * 3));
  const inAt = x.alloc(input.length * 4);
  new Float32Array(x.memory.buffer, inAt, input.length).set(input);
  const [h, wd, c, d] = new Int32Array(x.memory.buffer, x.run(at, packed, inAt, 5, 1), 4);
  assertEquals([h, wd, c], [1, 5, cout]);
  const out = new Float32Array(x.memory.buffer, d, 5 * cout);
  for (let p = 0; p < 5; p++) {
    for (let o = 0; o < cout; o++) {
      let s = bias[o];
      for (let i = 0; i < cin; i++) s += input[p * cin + i] * w[i * cout + o];
      assertAlmostEquals(out[p * cout + o], Math.max(0, s), 1e-5);
    }
  }
});
