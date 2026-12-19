// Small geo helpers shared by Edge Functions. Pure, so they are unit tested.
import { latLngToCell } from "npm:h3-js@4.2.1";

export type LatLng = { lat: number; lng: number };

/** True for a real WGS84 point (rejects NaN, strings, out of range). */
export function isLatLng(v: unknown): v is LatLng {
  if (typeof v !== "object" || v === null) return false;
  const { lat, lng } = v as Record<string, unknown>;
  return typeof lat === "number" && typeof lng === "number" &&
    Number.isFinite(lat) && Number.isFinite(lng) &&
    lat >= -90 && lat <= 90 && lng >= -180 && lng <= 180;
}

/** Decodes a Google/OSRM encoded polyline. precision 6 = OSRM polyline6. */
export function decodePolyline(encoded: string, precision = 6): LatLng[] {
  const factor = 10 ** precision;
  const points: LatLng[] = [];
  let index = 0, lat = 0, lng = 0;
  while (index < encoded.length) {
    for (const axis of [0, 1]) {
      let result = 0, shift = 0, byte: number;
      do {
        byte = encoded.charCodeAt(index++) - 63;
        result |= (byte & 0x1f) << shift;
        shift += 5;
      } while (byte >= 0x20);
      const delta = result & 1 ? ~(result >> 1) : result >> 1;
      if (axis === 0) lat += delta;
      else lng += delta;
    }
    points.push({ lat: lat / factor, lng: lng / factor });
  }
  return points;
}

/** H3 cells (res 9) along a route, in order, without repeats (D17 corridor). */
export function routeCells(points: LatLng[], res = 9): string[] {
  const cells: string[] = [];
  for (const p of points) {
    const c = latLngToCell(p.lat, p.lng, res);
    if (cells[cells.length - 1] !== c && !cells.includes(c)) cells.push(c);
  }
  return cells;
}

/** Route cache key: pickup + drop-off H3 res 10 cells + profile. */
export function routeCacheKey(pickup: LatLng, dropoff: LatLng, profile: string): string {
  return `${latLngToCell(pickup.lat, pickup.lng, 10)}:${latLngToCell(dropoff.lat, dropoff.lng, 10)}:${profile}`;
}
