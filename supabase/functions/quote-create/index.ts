// POST /quote-create  — the server-side delivery fee (Maps and routing §4, D22).
// Body: { service: "food"|"pasalubong"|"express", pickup:{lat,lng}, dropoff:{lat,lng}, size?: "small"|"medium"|"large" }
// Returns: { quote_id, fee_centavos, distance_m, duration_s, expires_at, polyline6 }
// Secrets: ROUTING_URL (OSRM moto-cheapest base URL), ROUTING_TOKEN (shared header).
import { createClient } from "npm:@supabase/supabase-js@2";
import { db } from "../_shared/db.ts";
import { decodePolyline, isLatLng, routeCacheKey, routeCells } from "../_shared/geo.ts";
import { corsHeaders, fail, json } from "../_shared/http.ts";

const SERVICES = new Set(["food", "pasalubong", "express"]);
const SIZES = new Set(["small", "medium", "large"]);
const PROFILE = "moto-cheapest";

type Route = { distance_m: number; duration_s: number; polyline6: string };

async function osrmRoute(pickup: { lat: number; lng: number }, dropoff: { lat: number; lng: number }): Promise<Route | null> {
  const base = Deno.env.get("ROUTING_URL");
  if (!base) throw new Error("Missing secret: ROUTING_URL");
  const coords = `${pickup.lng},${pickup.lat};${dropoff.lng},${dropoff.lat}`;
  const url = `${base.replace(/\/$/, "")}/route/v1/driving/${coords}?overview=full&geometries=polyline6&alternatives=false`;
  const res = await fetch(url, {
    headers: { "x-routing-token": Deno.env.get("ROUTING_TOKEN") ?? "" },
    signal: AbortSignal.timeout(8000),
  });
  if (!res.ok) throw new Error(`routing http ${res.status}`);
  const body = await res.json();
  if (body.code !== "Ok" || !body.routes?.length) return null;
  const r = body.routes[0];
  return { distance_m: Math.round(r.distance), duration_s: Math.round(r.duration), polyline6: r.geometry };
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return fail(405, "method_not_allowed", "Use POST.");

  const token = req.headers.get("Authorization")?.replace(/^Bearer\s+/i, "");
  if (!token) return fail(401, "no_session", "Please sign in again.");
  const admin = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, {
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const { data: userData } = await admin.auth.getUser(token);
  const userId = userData?.user?.id;
  if (!userId) return fail(401, "no_session", "Please sign in again.");

  let body: Record<string, unknown>;
  try {
    body = await req.json();
  } catch {
    return fail(400, "bad_json", "Bad request.");
  }
  const { service, pickup, dropoff } = body;
  const size = (body.size ?? "small") as string;
  if (typeof service !== "string" || !SERVICES.has(service) || !SIZES.has(size) || !isLatLng(pickup) || !isLatLng(dropoff)) {
    return fail(400, "bad_request", "Bad request.");
  }

  try {
    const sql = db();
    const key = routeCacheKey(pickup, dropoff, PROFILE);
    let route: Route | null = null;
    const [cached] = await sql`select distance_m, duration_s, polyline6 from core.route_cache where cache_key = ${key} and created_at > now() - interval '24 hours'`;
    if (cached) {
      route = { distance_m: cached.distance_m, duration_s: cached.duration_s, polyline6: cached.polyline6 };
    } else {
      route = await osrmRoute(pickup, dropoff);
      if (!route) return fail(422, "no_route", "We could not find a road route between these points.");
      await sql`insert into core.route_cache (cache_key, distance_m, duration_s, polyline6)
                values (${key}, ${route.distance_m}, ${route.duration_s}, ${route.polyline6})
                on conflict (cache_key) do update set distance_m = excluded.distance_m, duration_s = excluded.duration_s,
                  polyline6 = excluded.polyline6, created_at = now()`;
    }

    const cells = routeCells(decodePolyline(route.polyline6));
    const [q] = await sql`select id, fee_centavos, distance_m, duration_s, expires_at, polyline6
      from core.create_fee_quote(${userId}::uuid, ${service}::core.service_kind, ${size}::core.parcel_size,
        ${pickup.lat}, ${pickup.lng}, ${dropoff.lat}, ${dropoff.lng},
        ${route.distance_m}, ${route.duration_s}, ${route.polyline6}, ${cells}::text[])`;
    return json(200, {
      quote_id: q.id,
      fee_centavos: q.fee_centavos,
      distance_m: q.distance_m,
      duration_s: q.duration_s,
      expires_at: q.expires_at,
      polyline6: q.polyline6,
    });
  } catch (e) {
    const msg = (e as Error).message ?? "";
    if (msg.includes("outside_service_area")) return fail(422, "outside_service_area", "We do not deliver there yet.");
    if (msg.includes("distance_out_of_range")) return fail(422, "too_far", "This trip is too far for delivery.");
    console.error(`quote-create failed: ${msg}`);
    return fail(503, "routing_busy", "Delivery fee check is busy. Try again in a minute.");
  }
});
