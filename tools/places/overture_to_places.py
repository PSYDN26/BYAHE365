#!/usr/bin/env python3
"""Turns an Overture Maps places download (`overturemaps download --type=place
-f geojsonseq`) into rows for core.overture_places_load. Used only for the
staff checks on community suggestions, never shown in search.
Data: Overture Maps Foundation, CDLA-Permissive-2.0."""
import json
import sys


def name_of(props):
    names = props.get("names")
    if isinstance(names, str):
        try:
            names = json.loads(names)
        except ValueError:
            return names
    return (names or {}).get("primary") if isinstance(names, dict) else None


def category_of(props):
    for key in ("basic_category", "categories"):
        value = props.get(key)
        if isinstance(value, str) and value.startswith("{"):
            try:
                value = json.loads(value)
            except ValueError:
                pass
        if isinstance(value, dict):
            value = value.get("primary")
        if isinstance(value, str) and value:
            return value[:60]
    return None


def convert(lines, min_confidence=0.5):
    rows, seen = [], set()
    for line in lines:
        line = line.strip().lstrip("\x1e")
        if not line:
            continue
        feat = json.loads(line)
        props = feat.get("properties") or {}
        geom = feat.get("geometry") or {}
        fid = str(props.get("id") or feat.get("id") or "")
        name = (name_of(props) or "").strip()
        conf = props.get("confidence")
        if (geom.get("type") != "Point" or len(name) < 2 or not 3 <= len(fid) <= 64 or fid in seen
                or (isinstance(conf, (int, float)) and conf < min_confidence)):
            continue
        seen.add(fid)
        lng, lat = geom["coordinates"][:2]
        rows.append({"id": fid, "name": name[:160], "category": category_of(props),
                     "lat": round(lat, 7), "lng": round(lng, 7)})
    return rows


if __name__ == "__main__":
    with open(sys.argv[1], encoding="utf-8") as f:
        json.dump(convert(f), sys.stdout, ensure_ascii=False)
