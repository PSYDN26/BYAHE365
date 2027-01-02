#!/bin/sh
# Compiles engine.c into a TypeScript file (an Edge Function can't read files
# next to it). Needs clang and lld (Ubuntu: apt install clang lld).
set -eu
cd "$(dirname "$0")"
tmp=$(mktemp)
clang --target=wasm32 -O3 -msimd128 -mbulk-memory -ffast-math -nostdlib -Wall -Wextra \
  -Wl,--no-entry -Wl,--strip-all -o "$tmp" engine.c
{
  echo "// Made by tools/face-engine/build.sh from engine.c. Do not edit."
  printf 'export default "%s";\n' "$(base64 -w0 "$tmp")"
} > ../../supabase/functions/_shared/face/engine_wasm.ts
rm -f "$tmp"
