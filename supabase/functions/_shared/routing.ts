// OSRM client for the cheapest road route (D22). No straight-line fallback:
// if routing is not set up or down, callers must refuse to quote.

export type LatLng = { lat: number; lng: number };
export type Route = { distance_m: number; duration_s: number; polyline6: string };

/** Thrown when ROUTING_URL is not set (OSRM not deployed yet). */
export class RoutingNotConfigured extends Error {
  constructor() {
    super("routing_not_configured");
  }
}

export async function osrmRoute(
  pickup: LatLng,
  dropoff: LatLng,
  opts: { baseUrl?: string; token?: string; fetchFn?: typeof fetch } = {},
): Promise<Route | null> {
  const base = opts.baseUrl ?? Deno.env.get("ROUTING_URL");
  if (!base) throw new RoutingNotConfigured();
  const fetchFn = opts.fetchFn ?? fetch;
  const coords = `${pickup.lng},${pickup.lat};${dropoff.lng},${dropoff.lat}`;
  const url = `${base.replace(/\/$/, "")}/route/v1/driving/${coords}?overview=full&geometries=polyline6&alternatives=false`;
  const res = await fetchFn(url, {
    headers: { "x-routing-token": opts.token ?? Deno.env.get("ROUTING_TOKEN") ?? "" },
    signal: AbortSignal.timeout(8000),
  });
  if (!res.ok) throw new Error(`routing http ${res.status}`);
  const body = await res.json();
  if (body.code !== "Ok" || !body.routes?.length) return null;
  const r = body.routes[0];
  return { distance_m: Math.round(r.distance), duration_s: Math.round(r.duration), polyline6: r.geometry };
}
