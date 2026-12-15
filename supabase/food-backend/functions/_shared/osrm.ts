const BASE = Deno.env.get("OSRM_BASE_URL") ?? "https://router.project-osrm.org";

export interface OsrmResult {
  distance_km: number;
  duration_sec: number;
}

export async function osrmRoute(
  fromLng: number, fromLat: number,
  toLng: number, toLat: number
): Promise<OsrmResult | null> {
  try {
    const url = `${BASE}/route/v1/driving/${fromLng},${fromLat};${toLng},${toLat}?overview=false`;
    const res = await fetch(url, { signal: AbortSignal.timeout(3000) });
    if (!res.ok) return null;
    const data = await res.json();
    if (!data.routes?.length) return null;
    return {
      distance_km: data.routes[0].distance / 1000,
      duration_sec: data.routes[0].duration,
    };
  } catch {
    return null;
  }
}

export async function osrmTable(
  sources: Array<{ lng: number; lat: number }>,
  destination: { lng: number; lat: number }
): Promise<number[] | null> {
  if (!sources.length) return [];
  try {
    const allCoords = [...sources, destination]
      .map(({ lng, lat }) => `${lng},${lat}`)
      .join(";");
    const srcIdx = sources.map((_, i) => i).join(";");
    const dstIdx = sources.length;
    const url = `${BASE}/table/v1/driving/${allCoords}?sources=${srcIdx}&destinations=${dstIdx}`;
    const res = await fetch(url, { signal: AbortSignal.timeout(5000) });
    if (!res.ok) return null;
    const data = await res.json();
    return (data.durations as number[][] ?? []).map((row) => row[0]);
  } catch {
    return null;
  }
}

export function haversineKm(
  lat1: number, lng1: number,
  lat2: number, lng2: number
): number {
  const R = 6371;
  const dLat = (lat2 - lat1) * Math.PI / 180;
  const dLng = (lng2 - lng1) * Math.PI / 180;
  const a =
    Math.sin(dLat / 2) ** 2 +
    Math.cos(lat1 * Math.PI / 180) *
    Math.cos(lat2 * Math.PI / 180) *
    Math.sin(dLng / 2) ** 2;
  return R * 2 * Math.atan2(Math.sqrt(a), Math.sqrt(1 - a));
}

export function haversineEtaMinutes(distanceKm: number): number {
  return Math.ceil((distanceKm * 1.35) / 30 * 60);
}

export function secToMinutes(sec: number): number {
  return Math.ceil(sec / 60);
}
