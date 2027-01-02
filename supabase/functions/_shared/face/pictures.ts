// Small picture tools: open WebP/JPEG, make smaller, cut out.
import webpDecode, { init as webpInit } from "npm:@jsquash/webp@1.5.0/decode.js";
import jpegDecode, { init as jpegInit } from "npm:@jsquash/jpeg@1.6.0/decode.js";
import webpWasm from "./webp_wasm.ts";
import jpegWasm from "./jpeg_wasm.ts";

export type Picture = { data: Uint8ClampedArray | Uint8Array; width: number; height: number }; // RGBA

export function fromBase64(s: string): Uint8Array<ArrayBuffer> {
  const b = atob(s);
  const out = new Uint8Array(b.length);
  for (let i = 0; i < b.length; i++) out[i] = b.charCodeAt(i);
  return out;
}

let webpReady: Promise<void> | undefined;
let jpegReady: Promise<void> | undefined;

/** Opens a WebP or JPEG. Throws on anything else or on a picture over 12 million dots. */
export async function open(bytes: Uint8Array<ArrayBuffer>): Promise<Picture> {
  const isWebp = bytes.length > 30 && bytes[0] === 0x52 && bytes[8] === 0x57 && bytes[9] === 0x45;
  const isJpeg = bytes[0] === 0xff && bytes[1] === 0xd8;
  if (!isWebp && !isJpeg) throw new Error("unknown_picture");
  if (dots(bytes, isWebp) > 12e6) throw new Error("picture_too_big");
  if (isWebp) {
    webpReady ??= WebAssembly.compile(fromBase64(webpWasm)).then((m) => webpInit(m)) as Promise<void>;
    await webpReady;
    return plain(await webpDecode(bytes.buffer));
  }
  jpegReady ??= WebAssembly.compile(fromBase64(jpegWasm)).then((m) => jpegInit(m)) as Promise<void>;
  await jpegReady;
  return plain(await jpegDecode(bytes.buffer));
}

// The decoders give an ImageData, whose fields are slow to read in a loop.
const plain = (i: ImageData): Picture => ({ data: i.data as Uint8ClampedArray, width: i.width, height: i.height });

// The size from the header, before anything is opened.
function dots(b: Uint8Array, isWebp: boolean): number {
  const u16 = (i: number) => b[i] | (b[i + 1] << 8);
  if (isWebp) {
    const kind = String.fromCharCode(b[12], b[13], b[14], b[15]);
    if (kind === "VP8X") return (1 + u16(24) + (b[26] << 16)) * (1 + u16(27) + (b[29] << 16));
    if (kind === "VP8L") {
      return (1 + (u16(21) & 0x3fff)) * (1 + (((b[22] >> 6) | (b[23] << 2) | ((b[24] & 0xf) << 10)) & 0x3fff));
    }
    return (u16(26) & 0x3fff) * (u16(28) & 0x3fff);
  }
  for (let i = 2; i + 9 < b.length;) {
    if (b[i] !== 0xff) break;
    const m = b[i + 1];
    if (m >= 0xc0 && m <= 0xcf && m !== 0xc4 && m !== 0xc8 && m !== 0xcc) {
      return ((b[i + 5] << 8) | b[i + 6]) * ((b[i + 7] << 8) | b[i + 8]);
    }
    i += 2 + ((b[i + 2] << 8) | b[i + 3]);
  }
  throw new Error("unknown_picture");
}

export type Box = { x: number; y: number; w: number; h: number };

/** Cuts [box] and makes it [w] x [h] by averaging, as BGR floats (what the face finder reads). */
export function shrink(p: Picture, box: Box, w: number, h: number, out: Float32Array, outWidth = w): void {
  const sx = box.w / w, sy = box.h / h;
  for (let y = 0; y < h; y++) {
    const y0 = Math.max(0, Math.floor(box.y + y * sy));
    const y1 = Math.min(p.height, Math.max(y0 + 1, Math.floor(box.y + (y + 1) * sy)));
    for (let x = 0; x < w; x++) {
      const x0 = Math.max(0, Math.floor(box.x + x * sx));
      const x1 = Math.min(p.width, Math.max(x0 + 1, Math.floor(box.x + (x + 1) * sx)));
      let r = 0, g = 0, b = 0, n = 0;
      for (let v = y0; v < y1; v++) {
        for (let i = (v * p.width + x0) * 4, e = i + (x1 - x0) * 4; i < e; i += 4) {
          r += p.data[i];
          g += p.data[i + 1];
          b += p.data[i + 2];
          n++;
        }
      }
      const o = (y * outWidth + x) * 3;
      if (n) {
        out[o] = b / n;
        out[o + 1] = g / n;
        out[o + 2] = r / n;
      }
    }
  }
}
