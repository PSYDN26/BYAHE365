// Just enough DER and CBOR to read an Apple App Attest answer (B365-089).
// Throws on anything it does not expect.

export type Der = { tag: number; body: Uint8Array; raw: Uint8Array; next: number };

/** One DER value at [at]. */
export function der(b: Uint8Array, at = 0): Der {
  let i = at;
  const need = (n: number) => {
    if (i + n > b.length) throw new Error("der: too short");
  };
  need(2);
  let tag = b[i++];
  if ((tag & 0x1f) === 0x1f) {
    // Long tag numbers are only passed over, never read.
    do need(1); while (b[i++] & 0x80);
    tag = -1;
  }
  need(1);
  let len = b[i++];
  if (len & 0x80) {
    const n = len & 0x7f;
    if (n < 1 || n > 3) throw new Error("der: length");
    need(n);
    len = 0;
    for (let k = 0; k < n; k++) len = len * 256 + b[i++];
  }
  need(len);
  return { tag, body: b.subarray(i, i + len), raw: b.subarray(at, i + len), next: i + len };
}

/** The values inside a SEQUENCE or another holder. */
export function parts(b: Uint8Array): Der[] {
  const out: Der[] = [];
  for (let at = 0; at < b.length;) {
    const d = der(b, at);
    out.push(d);
    at = d.next;
  }
  return out;
}

const hex = (b: Uint8Array) => Array.from(b, (x) => x.toString(16).padStart(2, "0")).join("");

function time(d: Der): number {
  const s = new TextDecoder().decode(d.body);
  const full = d.tag === 0x17 ? (Number(s.slice(0, 2)) < 50 ? "20" : "19") + s : s;
  const m = /^(\d{4})(\d\d)(\d\d)(\d\d)(\d\d)(\d\d)Z$/.exec(full);
  if (!m) throw new Error("der: time");
  return Date.UTC(+m[1], +m[2] - 1, +m[3], +m[4], +m[5], +m[6]);
}

export type Cert = {
  tbs: Uint8Array;
  /** Hex of the signature algorithm OID. */
  algorithm: string;
  signature: Uint8Array;
  /** Uncompressed point, 04 || x || y. */
  key: Uint8Array;
  from: number;
  until: number;
  ca: boolean;
  /** OID hex to the bytes inside the extension's octet string. */
  extensions: Map<string, Uint8Array>;
};

export function certificate(bytes: Uint8Array): Cert {
  const whole = der(bytes);
  if (whole.tag !== 0x30 || whole.next !== bytes.length) throw new Error("cert: not one value");
  const [tbs, alg, sig] = parts(whole.body);
  const f = parts(tbs.body);
  if (f[0].tag === 0xa0) f.shift(); // version
  // serial, algorithm, issuer, validity, subject, key, ...
  const [from, until] = parts(f[3].body).map(time);
  const point = parts(f[5].body)[1];
  if (point.tag !== 0x03 || point.body[0] !== 0 || point.body[1] !== 4) throw new Error("cert: key");
  const extensions = new Map<string, Uint8Array>();
  const holder = f.find((x) => x.tag === 0xa3);
  for (const e of holder ? parts(parts(holder.body)[0].body) : []) {
    const p = parts(e.body);
    extensions.set(hex(p[0].body), p[p.length - 1].body);
  }
  const basic = extensions.get("551d13");
  const inner = basic ? parts(der(basic).body)[0] : undefined;
  return {
    tbs: tbs.raw,
    algorithm: hex(parts(alg.body)[0].body),
    signature: sig.body.subarray(1),
    key: point.body.subarray(1),
    from,
    until,
    ca: inner?.tag === 0x01 && inner.body[0] !== 0,
    extensions,
  };
}

export type Cbor = number | string | boolean | null | Uint8Array | Cbor[] | Map<Cbor, Cbor>;

/** One CBOR value at [at], and where the next one starts. */
export function cbor(b: Uint8Array, at = 0, depth = 0): { value: Cbor; next: number } {
  if (depth > 8 || at >= b.length) throw new Error("cbor");
  const type = b[at] >> 5;
  const low = b[at] & 0x1f;
  let i = at + 1;
  let n = low;
  if (low >= 24) {
    const size = { 24: 1, 25: 2, 26: 4 }[low];
    if (!size || i + size > b.length) throw new Error("cbor: number");
    n = 0;
    for (let k = 0; k < size; k++) n = n * 256 + b[i++];
  }
  switch (type) {
    case 0:
      return { value: n, next: i };
    case 1:
      return { value: -1 - n, next: i };
    case 2:
    case 3: {
      if (i + n > b.length) throw new Error("cbor: too short");
      const x = b.subarray(i, i + n);
      return { value: type === 2 ? x : new TextDecoder().decode(x), next: i + n };
    }
    case 4: {
      const out: Cbor[] = [];
      for (let k = 0; k < n; k++) {
        const v = cbor(b, i, depth + 1);
        out.push(v.value);
        i = v.next;
      }
      return { value: out, next: i };
    }
    case 5: {
      const out = new Map<Cbor, Cbor>();
      for (let k = 0; k < n; k++) {
        const key = cbor(b, i, depth + 1);
        const v = cbor(b, key.next, depth + 1);
        out.set(key.value, v.value);
        i = v.next;
      }
      return { value: out, next: i };
    }
    case 7:
      if (low === 20 || low === 21) return { value: low === 21, next: i };
      if (low === 22) return { value: null, next: i };
  }
  throw new Error("cbor: type");
}
