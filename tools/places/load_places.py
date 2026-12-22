#!/usr/bin/env python3
"""Loads place rows into staging through the Supabase Management API
(database/query), in batches, then swaps them live in one call.
Usage: load_places.py rows.json [osm|overture]
Env: SUPABASE_ACCESS_TOKEN, PROJECT_REF. Never prints the token."""
import json
import os
import sys
import time
import urllib.request

API = "https://api.supabase.com/v1/projects/{ref}/database/query"
BATCH = 1500
TAG = "$places_j$"


def query(sql):
    req = urllib.request.Request(
        API.format(ref=os.environ["PROJECT_REF"]),
        data=json.dumps({"query": sql}).encode(),
        headers={"Authorization": "Bearer " + os.environ["SUPABASE_ACCESS_TOKEN"],
                 "Content-Type": "application/json", "User-Agent": "byahe365-places-import"},
        method="POST",
    )
    for attempt in range(4):
        try:
            with urllib.request.urlopen(req, timeout=120) as res:
                return json.loads(res.read() or b"null")
        except urllib.error.HTTPError as e:
            body = e.read().decode(errors="replace")[:500]
            if e.code < 500:
                sys.exit(f"query failed ({e.code}): {body}")
        except urllib.error.URLError:
            pass
        time.sleep(2 ** attempt)
    sys.exit("query failed after retries")


def main(path, target="osm"):
    if target not in ("osm", "overture"):
        sys.exit("target must be osm or overture")
    rows = json.load(open(path, encoding="utf-8"))
    if len(rows) < 100:
        sys.exit(f"only {len(rows)} rows: refusing to load")
    query(f"truncate core.{target}_places_import")
    loaded = 0
    for i in range(0, len(rows), BATCH):
        chunk = json.dumps(rows[i:i + BATCH], ensure_ascii=False)
        if TAG in chunk:
            sys.exit("unexpected quote tag in data")
        loaded += query(f"select core.{target}_places_load({TAG}{chunk}{TAG}::jsonb) as n")[0]["n"]
    live = query(f"select core.{target}_places_swap() as n")[0]["n"]
    print(f"rows read {len(rows)}, loaded {loaded}, live {live}")


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2] if len(sys.argv) > 2 else "osm")
