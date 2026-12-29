#!/usr/bin/env python3
"""Turns an `osmium export -f geojsonseq -u type_id` file into the rows that
name a map pin (B365-071): named roads for core.osm_streets_load, or mapped
house numbers for core.osm_house_numbers_load. Prints one JSON array.
Usage: osm_to_streets.py FILE streets|numbers

House numbers are kept without any name or contact detail. Data: (c)
OpenStreetMap contributors, ODbL.
"""
import json
import re
import sys

from osm_to_places import centre

# Not a street a rider can use as an address.
SKIP_ROADS = {"proposed", "construction", "bus_stop", "platform", "steps", "corridor",
              "raceway", "elevator", "rest_area", "services", "street_lamp", "crossing"}


def features(lines):
    for line in lines:
        line = line.strip().lstrip("\x1e")
        if line:
            yield json.loads(line)


def streets(lines):
    rows, seen = [], set()
    for feat in features(lines):
        tags, geom = feat.get("properties") or {}, feat.get("geometry") or {}
        fid, name = str(feat.get("id") or ""), (tags.get("name") or "").strip()
        if not re.fullmatch(r"w[0-9]+", fid) or fid in seen or len(name) < 2:
            continue
        road = tags.get("highway")
        if not road or road in SKIP_ROADS:
            continue
        line = geom.get("coordinates")
        if geom.get("type") == "Polygon":  # a closed loop road
            line = line[0]
        elif geom.get("type") != "LineString":
            continue
        seen.add(fid)
        rows.append({"id": fid, "name": name[:120],
                     "line": [[round(x, 6), round(y, 6)] for x, y, *_ in line]})
    return rows


def numbers(lines):
    rows, seen = [], set()
    for feat in features(lines):
        tags, fid = feat.get("properties") or {}, str(feat.get("id") or "")
        number = (tags.get("addr:housenumber") or "").strip()
        point = centre(feat.get("geometry") or {})
        if not number or len(number) > 20 or not point or not re.fullmatch(r"[nwr][0-9]+", fid) or fid in seen:
            continue
        seen.add(fid)
        row = {"id": fid, "number": number, "lat": round(point[0], 7), "lng": round(point[1], 7)}
        street = (tags.get("addr:street") or "").strip()
        if street:
            row["street"] = street[:120]
        rows.append(row)
    return rows


if __name__ == "__main__":
    with open(sys.argv[1], encoding="utf-8") as f:
        json.dump({"streets": streets, "numbers": numbers}[sys.argv[2]](f), sys.stdout, ensure_ascii=False)
