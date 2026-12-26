#!/usr/bin/env python3
"""Turns an `osmium export -f geojsonseq -u type_id` file into place rows for
core.osm_places_load (ENH-003 place search). Prints one JSON array.

Keeps named places only: landmarks, shops, food, schools, churches,
terminals, offices and settlements (barangays are OSM place=village/hamlet).
Never keeps houses or private dwellings. Data: (c) OpenStreetMap
contributors, ODbL.
"""
import json
import re
import sys

KEYS = ("amenity", "shop", "tourism", "leisure", "office", "healthcare",
        "public_transport", "aeroway", "historic", "place", "building")
SKIP = {
    "amenity": {"parking_space", "bench", "waste_basket", "waste_disposal", "vending_machine",
                "recycling", "grave_yard", "shelter", "toilets", "telephone", "drinking_water"},
    "place": {"isolated_dwelling", "plot", "farm", "locality", "islet"},
    "building": {"house", "residential", "detached", "apartments", "hut", "yes", "roof",
                 "shed", "garage", "garages", "construction", "farm_auxiliary"},
}
ALT_KEYS = ("alt_name", "old_name", "short_name", "official_name", "loc_name", "name:en", "name:tl")
SAFE = re.compile(r"[^a-z_]")


def category(tags):
    for key in KEYS:
        value = tags.get(key)
        if not value or value in SKIP.get(key, ()):
            continue
        cat = SAFE.sub("", value.split(";")[0].strip().lower().replace(" ", "_"))[:40]
        if len(cat) >= 2:
            return cat
    return None


def centre(geom):
    kind, coords = geom.get("type"), geom.get("coordinates")
    if kind == "Point":
        return coords[1], coords[0]
    if kind == "LineString":
        pts = coords
    elif kind == "Polygon":
        pts = coords[0]
    elif kind == "MultiPolygon":
        pts = max((p[0] for p in coords), key=len)
    else:
        return None
    if not pts:
        return None
    return (sum(p[1] for p in pts) / len(pts), sum(p[0] for p in pts) / len(pts))


def convert(lines):
    rows, seen = [], set()
    for line in lines:
        line = line.strip().lstrip("\x1e")
        if not line:
            continue
        feat = json.loads(line)
        tags = feat.get("properties") or {}
        name = (tags.get("name") or "").strip()
        fid = str(feat.get("id") or "")
        if len(name) < 2 or not re.fullmatch(r"[nwr][0-9]+", fid) or fid in seen:
            continue
        cat = category(tags)
        point = centre(feat.get("geometry") or {})
        if not cat or not point:
            continue
        alts = []
        for k in ALT_KEYS:
            v = (tags.get(k) or "").strip()
            if v and v.lower() != name.lower() and v not in alts:
                alts.append(v)
        seen.add(fid)
        row = {"id": fid, "name": name[:120], "category": cat,
               "lat": round(point[0], 7), "lng": round(point[1], 7)}
        if alts:
            row["alt"] = " | ".join(alts)[:300]
        rows.append(row)
    return rows


if __name__ == "__main__":
    with open(sys.argv[1], encoding="utf-8") as f:
        json.dump(convert(f), sys.stdout, ensure_ascii=False)
