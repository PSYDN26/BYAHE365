// A very small neural network runner for two models: YuNet (finds faces) and
// SFace (turns an aligned face into 128 numbers). It exists because the usual
// runtime (ONNX Runtime for the web) needs about 1.7 s of CPU and 400 MB, and
// a Supabase Edge Function may use 2 s and 256 MB.
//
// All tensors are height x width x channels, float32. export.py writes the
// model files; build.sh compiles this to supabase/functions/_shared/face.
#include <stdint.h>
#include <wasm_simd128.h>

#define EXPORT(n) __attribute__((export_name(n)))
typedef v128_t f4;
extern unsigned char __heap_base;
static uintptr_t top = 0;

static void *bump(uintptr_t n) {
  if (!top) top = ((uintptr_t)&__heap_base + 15) & ~(uintptr_t)15;
  uintptr_t p = top;
  top = (top + n + 15) & ~(uintptr_t)15;
  uintptr_t have = (uintptr_t)__builtin_wasm_memory_size(0) << 16;
  if (top > have && __builtin_wasm_memory_grow(0, (top - have + 65535) >> 16) == (unsigned long)-1)
    __builtin_trap();
  return (void *)p;
}
EXPORT("alloc") void *alloc(int n) { return bump((uintptr_t)n); }
EXPORT("mark") uintptr_t mark(void) { bump(0); return top; }
EXPORT("release") void release(uintptr_t m) { top = m; }

enum { CONV3 = 1, DW3, PW, POOL, UPADD, GEMM };
enum { NONE = 0, RELU, PRELU };
typedef struct { int32_t op, a, b, out, cin, cout, stride, act, w, scale, bias, slope; } Op;
typedef struct { int32_t magic, n_ops, n_slots, n_out; int32_t outs[16]; } Head;
typedef struct { int h, w, c; int cap; float *d; } T;

#define PACK 8
// [in][out] weights to blocks of 8 outputs: [out/8][in][8].
static float *pack(const float *w, int cin, int cout) {
  int blocks = (cout + PACK - 1) / PACK;
  float *p = bump((uintptr_t)blocks * cin * PACK * 4);
  for (int b = 0; b < blocks; b++)
    for (int i = 0; i < cin; i++)
      for (int k = 0; k < PACK; k++) {
        int o = b * PACK + k;
        p[(b * cin + i) * PACK + k] = o < cout ? w[i * cout + o] : 0;
      }
  return p;
}
static float *pack8(const int8_t *w, const float *s, int cin, int cout) {
  int blocks = (cout + PACK - 1) / PACK;
  float *p = bump((uintptr_t)blocks * cin * PACK * 4);
  for (int b = 0; b < blocks; b++)
    for (int i = 0; i < cin; i++)
      for (int k = 0; k < PACK; k++) {
        int o = b * PACK + k;
        p[(b * cin + i) * PACK + k] = o < cout ? w[i * cout + o] * s[o] : 0;
      }
  return p;
}

static inline f4 act4(f4 v, int act, const float *slope) {
  if (act == RELU) return wasm_f32x4_max(v, wasm_f32x4_const_splat(0));
  if (act == PRELU)
    return wasm_v128_bitselect(wasm_f32x4_mul(v, wasm_v128_load(slope)), v,
                               wasm_f32x4_lt(v, wasm_f32x4_const_splat(0)));
  return v;
}

// n rows of cin inputs (row length `step` floats) to n rows of cout outputs.
static void matmul(const float *in, int step, int n, int cin, int cout, const float *w,
                   const float *bias, int act, const float *slope, float *out) {
  int blocks = (cout + PACK - 1) / PACK;
  float tail[PACK], bt[PACK], st[PACK];
  for (int b = 0; b < blocks; b++) {
    const float *wb = w + (uintptr_t)b * cin * PACK;
    int o = b * PACK, left = cout - o < PACK ? cout - o : PACK;
    const float *bs = bias + o, *sl = slope ? slope + o : 0;
    if (left < PACK) {
      for (int k = 0; k < PACK; k++) {
        bt[k] = k < left ? bs[k] : 0;
        st[k] = sl && k < left ? sl[k] : 0;
      }
      bs = bt;
      sl = st;
    }
    f4 b0 = wasm_v128_load(bs), b1 = wasm_v128_load(bs + 4);
    for (int p = 0; p < n;) {
      int rows = n - p >= 4 ? 4 : 1;
      const float *r0 = in + (uintptr_t)p * step;
      f4 s[8];
      if (rows == 4) {
        const float *r1 = r0 + step, *r2 = r1 + step, *r3 = r2 + step;
        f4 a0 = b0, a1 = b1, c0 = b0, c1 = b1, d0 = b0, d1 = b1, e0 = b0, e1 = b1;
        for (int i = 0; i < cin; i++) {
          f4 w0 = wasm_v128_load(wb + i * PACK), w1 = wasm_v128_load(wb + i * PACK + 4);
          f4 x = wasm_v128_load32_splat(r0 + i);
          a0 = wasm_f32x4_add(a0, wasm_f32x4_mul(x, w0));
          a1 = wasm_f32x4_add(a1, wasm_f32x4_mul(x, w1));
          x = wasm_v128_load32_splat(r1 + i);
          c0 = wasm_f32x4_add(c0, wasm_f32x4_mul(x, w0));
          c1 = wasm_f32x4_add(c1, wasm_f32x4_mul(x, w1));
          x = wasm_v128_load32_splat(r2 + i);
          d0 = wasm_f32x4_add(d0, wasm_f32x4_mul(x, w0));
          d1 = wasm_f32x4_add(d1, wasm_f32x4_mul(x, w1));
          x = wasm_v128_load32_splat(r3 + i);
          e0 = wasm_f32x4_add(e0, wasm_f32x4_mul(x, w0));
          e1 = wasm_f32x4_add(e1, wasm_f32x4_mul(x, w1));
        }
        s[0] = a0; s[1] = a1; s[2] = c0; s[3] = c1; s[4] = d0; s[5] = d1; s[6] = e0; s[7] = e1;
      } else {
        f4 a0 = b0, a1 = b1;
        for (int i = 0; i < cin; i++) {
          f4 x = wasm_v128_load32_splat(r0 + i);
          a0 = wasm_f32x4_add(a0, wasm_f32x4_mul(x, wasm_v128_load(wb + i * PACK)));
          a1 = wasm_f32x4_add(a1, wasm_f32x4_mul(x, wasm_v128_load(wb + i * PACK + 4)));
        }
        s[0] = a0; s[1] = a1;
      }
      for (int r = 0; r < rows; r++) {
        float *dst = out + (uintptr_t)(p + r) * cout + o;
        float *to = left < PACK ? tail : dst;
        wasm_v128_store(to, act4(s[r * 2], act, sl));
        wasm_v128_store(to + 4, act4(s[r * 2 + 1], act, sl + 4));
        if (left < PACK) for (int k = 0; k < left; k++) dst[k] = tail[k];
      }
      p += rows;
    }
  }
}

static void dw3(const T *in, T *out, int stride, const float *w, const float *bias, int act, const float *slope) {
  int c = in->c;
  for (int y = 0; y < out->h; y++)
    for (int x = 0; x < out->w; x++) {
      float *dst = out->d + (uintptr_t)(y * out->w + x) * c;
      const float *src[9];
      const float *ws[9];
      int n = 0;
      for (int ky = 0; ky < 3; ky++)
        for (int kx = 0; kx < 3; kx++) {
          int sy = y * stride + ky - 1, sx = x * stride + kx - 1;
          if (sy < 0 || sx < 0 || sy >= in->h || sx >= in->w) continue;
          src[n] = in->d + (uintptr_t)(sy * in->w + sx) * c;
          ws[n++] = w + (ky * 3 + kx) * c;
        }
      int k = 0;
      for (; k + 4 <= c; k += 4) {
        f4 s = wasm_v128_load(bias + k);
        for (int i = 0; i < n; i++)
          s = wasm_f32x4_add(s, wasm_f32x4_mul(wasm_v128_load(src[i] + k), wasm_v128_load(ws[i] + k)));
        wasm_v128_store(dst + k, act4(s, act, slope ? slope + k : 0));
      }
      for (; k < c; k++) {
        float s = bias[k];
        for (int i = 0; i < n; i++) s += src[i][k] * ws[i][k];
        dst[k] = s < 0 && act ? (act == RELU ? 0 : s * slope[k]) : s;
      }
    }
}

// Prepares the weights of a model file once. Returns a handle for run().
EXPORT("prepare") float **prepare(const uint8_t *m) {
  const Head *h = (const Head *)m;
  const Op *ops = (const Op *)(m + sizeof(Head));
  float **packed = bump((uintptr_t)h->n_ops * sizeof(float *));
  for (int i = 0; i < h->n_ops; i++) {
    const Op *o = ops + i;
    int cin = o->op == CONV3 ? o->cin * 9 : o->cin;
    packed[i] = 0;
    if (o->op == PW && o->scale) packed[i] = pack8((const int8_t *)(m + o->w), (const float *)(m + o->scale), cin, o->cout);
    else if (o->op == PW || o->op == CONV3) packed[i] = pack((const float *)(m + o->w), cin, o->cout);
  }
  return packed;
}

// Runs a model on a w x h x 3 picture. Returns an array of {h, w, c, data}
// for each output. Everything it allocates goes away with release(mark).
EXPORT("run") int32_t *run(const uint8_t *m, float **packed, float *input, int w, int h) {
  const Head *hd = (const Head *)m;
  const Op *ops = (const Op *)(m + sizeof(Head));
  T *t = bump((uintptr_t)hd->n_slots * sizeof(T));
  T *cur = bump((uintptr_t)hd->n_slots * sizeof(T));
  for (int i = 0; i < hd->n_slots; i++) t[i] = (T){0, 0, 0, 0, 0};
  // First the shapes, so that every slot is allocated once at its biggest size.
  for (int pass = 0; pass < 2; pass++) {
    if (pass)
      for (int i = 1; i < hd->n_slots; i++) t[i].d = bump((uintptr_t)t[i].cap * 4);
    for (int i = 0; i < hd->n_slots; i++) cur[i] = t[i];
    cur[0] = (T){h, w, 3, h * w * 3, input};
    for (int i = 0; i < hd->n_ops; i++) {
      const Op *o = ops + i;
      T a = cur[o->a], r = {(a.h + o->stride - 1) / o->stride, (a.w + o->stride - 1) / o->stride, o->cout, 0, 0};
      if (o->op == GEMM) r.h = r.w = 1;
      int size = r.h * r.w * r.c;
      if (!pass) {
        if (size > t[o->out].cap) t[o->out].cap = size;
        cur[o->out] = r;
        continue;
      }
      r.d = t[o->out].d;
      r.cap = t[o->out].cap;
      const float *bias = (const float *)(m + o->bias), *slope = o->slope ? (const float *)(m + o->slope) : 0;
      switch (o->op) {
        case PW:
          matmul(a.d, a.c, a.h * a.w, a.c, o->cout, packed[i], bias, o->act, slope, r.d);
          break;
        case DW3:
          dw3(&a, &r, o->stride, (const float *)(m + o->w), bias, o->act, slope);
          break;
        case CONV3: {
          uintptr_t keep = top;
          int n = a.c * 9;
          float *row = bump((uintptr_t)r.w * n * 4);
          for (int y = 0; y < r.h; y++) {
            float *p = row;
            for (int x = 0; x < r.w; x++)
              for (int ky = -1; ky < 2; ky++)
                for (int kx = -1; kx < 2; kx++) {
                  int sy = y * o->stride + ky, sx = x * o->stride + kx;
                  int in = sy >= 0 && sx >= 0 && sy < a.h && sx < a.w;
                  for (int c = 0; c < a.c; c++) *p++ = in ? a.d[(sy * a.w + sx) * a.c + c] : 0;
                }
            matmul(row, n, r.w, n, o->cout, packed[i], bias, o->act, slope, r.d + (uintptr_t)y * r.w * r.c);
          }
          top = keep;
          break;
        }
        case POOL:
          for (int y = 0; y < r.h; y++)
            for (int x = 0; x < r.w; x++)
              for (int c = 0; c < a.c; c++) {
                float v = -1e30f;
                for (int k = 0; k < 4; k++) {
                  int sy = y * 2 + (k >> 1), sx = x * 2 + (k & 1);
                  if (sy < a.h && sx < a.w) {
                    float q = a.d[(sy * a.w + sx) * a.c + c];
                    if (q > v) v = q;
                  }
                }
                r.d[(y * r.w + x) * r.c + c] = v;
              }
          break;
        case UPADD: {
          T b = cur[o->b];
          for (int y = 0; y < r.h; y++)
            for (int x = 0; x < r.w; x++) {
              const float *p = a.d + (y * a.w + x) * a.c, *q = b.d + ((y / 2) * b.w + x / 2) * b.c;
              float *z = r.d + (y * r.w + x) * r.c;
              for (int c = 0; c < a.c; c++) z[c] = p[c] + q[c];
            }
          break;
        }
        case GEMM: {
          const int8_t *wt = (const int8_t *)(m + o->w);
          const float *sc = (const float *)(m + o->scale);
          int n = o->cin;
          for (int k = 0; k < o->cout; k++, wt += n) {
            f4 s = wasm_f32x4_const_splat(0), s2 = s;
            for (int j = 0; j + 8 <= n; j += 8) {
              v128_t q = wasm_i16x8_load8x8(wt + j);
              s = wasm_f32x4_add(s, wasm_f32x4_mul(wasm_f32x4_convert_i32x4(wasm_i32x4_extend_low_i16x8(q)), wasm_v128_load(a.d + j)));
              s2 = wasm_f32x4_add(s2, wasm_f32x4_mul(wasm_f32x4_convert_i32x4(wasm_i32x4_extend_high_i16x8(q)), wasm_v128_load(a.d + j + 4)));
            }
            s = wasm_f32x4_add(s, s2);
            r.d[k] = (wasm_f32x4_extract_lane(s, 0) + wasm_f32x4_extract_lane(s, 1) + wasm_f32x4_extract_lane(s, 2) +
                      wasm_f32x4_extract_lane(s, 3)) * sc[k] + bias[k];
          }
          break;
        }
      }
      cur[o->out] = r;
    }
  }
  int32_t *res = bump((uintptr_t)hd->n_out * 16);
  for (int i = 0; i < hd->n_out; i++) {
    T *o = cur + hd->outs[i];
    res[i * 4] = o->h;
    res[i * 4 + 1] = o->w;
    res[i * 4 + 2] = o->c;
    res[i * 4 + 3] = (int32_t)(uintptr_t)o->d;
  }
  return res;
}
