#!/usr/bin/env python3
"""Refuse a production app build whose env/prod.json is not ready.

Usage: python tools/prod/preflight.py env/prod.json   (exit 1 when not ready)
The values are public (they ship inside the apps); this only checks they are
filled and do not point at staging.
"""
import json
import sys

STAGING_REF = "jpvzoqzzxdulxlvomofe"
REQUIRED = ["SUPABASE_URL", "SUPABASE_PUBLISHABLE_KEY", "MAP_TILE_URL", "TURNSTILE_SITE_KEY"]


def problems(env: dict) -> list[str]:
    out = []
    if env.get("STAGE") != "prod":
        out.append("STAGE must be prod")
    for k in REQUIRED:
        if not str(env.get(k, "")).strip():
            out.append(f"{k} is empty")
    url = str(env.get("SUPABASE_URL", ""))
    if STAGING_REF in url:
        out.append("SUPABASE_URL is the staging project")
    if url and not url.startswith("https://"):
        out.append("SUPABASE_URL must be https")
    key = str(env.get("SUPABASE_PUBLISHABLE_KEY", ""))
    if key and not key.startswith("sb_publishable_"):
        out.append("SUPABASE_PUBLISHABLE_KEY must be a publishable key (never a secret/service key)")
    if any(str(v).startswith(("sb_secret_", "eyJ")) for v in env.values()):
        out.append("a secret-looking value is in the env file")
    return out


if __name__ == "__main__":
    found = problems(json.load(open(sys.argv[1])))
    for p in found:
        print(f"::error::{p}")
    if found:
        sys.exit(1)
    print("env file ready for production builds")
