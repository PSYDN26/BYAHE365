# WebP encoder for browsers that can't make WebP (Safari)

libwebp as WebAssembly, from npm `@jsquash/webp` 1.5.0 (`codec/enc`, not changed). Apache-2.0, see LICENSE; libwebp: LICENSE.libwebp.md.
Loads only when the browser's own canvas can't save WebP. The photo stays in the browser until it is sent.
Used by `packages/feature_profile/lib/src/media/pick_web.dart`. Same files in `apps/customer/web` and `apps/web/web`.
