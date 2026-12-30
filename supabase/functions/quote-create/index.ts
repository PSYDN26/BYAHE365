// POST /quote-create  — the server-side delivery fee (Maps and routing §4, D22).
// Body: { service: "food"|"pasalubong"|"express", pickup:{lat,lng}, dropoff:{lat,lng}, size?: "small"|"medium"|"large" }
// Returns: { quote_id, fee_centavos, booking_fee_centavos, convenience_fee_centavos, distance_m, duration_s, expires_at, polyline6 }
// Secrets: ROUTING_URL (OSRM moto-cheapest base URL), ROUTING_TOKEN (shared header).
import { createClient } from "npm:@supabase/supabase-js@2";
import { db } from "../_shared/db.ts";
import { decodePolyline, isLatLng, routeCacheKey, routeCells } from "../_shared/geo.ts";
import { ruleError } from "../_shared/action.ts";
import { corsHeaders, fail, json } from "../_shared/http.ts";
import { osrmRoute, type Route, RoutingNotConfigured } from "../_shared/routing.ts";

const SERVICES = new Set(["food", "pasalubong", "express"]);
const SIZES = new Set(["small", "medium", "large"]);
const PROFILE = "moto-cheapest";
const OUTSIDE = {
  pickup: "The pick-up point is outside our service area. Move the pin inside the area we serve.",
  dropoff: "The drop-off point is outside our service area. Move the pin inside the area we serve.",
};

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
    // Service-area check first (ENH-002): cheap, and names the point that is outside.
    const [areas] = await sql`select core.service_area_at(${pickup.lat}, ${pickup.lng}) as pickup,
      core.service_area_at(${dropoff.lat}, ${dropoff.lng}) as dropoff`;
    if (!areas.pickup) return fail(422, "pickup_outside_service_area", OUTSIDE.pickup);
    if (!areas.dropoff) return fail(422, "dropoff_outside_service_area", OUTSIDE.dropoff);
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
    const [q] = await sql`select id, fee_centavos, booking_fee_centavos, convenience_fee_centavos, distance_m, duration_s, expires_at, polyline6
      from core.create_fee_quote(${userId}::uuid, ${service}::core.service_kind, ${size}::core.parcel_size,
        ${pickup.lat}, ${pickup.lng}, ${dropoff.lat}, ${dropoff.lng},
        ${route.distance_m}, ${route.duration_s}, ${route.polyline6}, ${cells}::text[])`;
    return json(200, {
      quote_id: q.id,
      fee_centavos: q.fee_centavos,
      booking_fee_centavos: q.booking_fee_centavos,
      convenience_fee_centavos: q.convenience_fee_centavos,
      distance_m: q.distance_m,
      duration_s: q.duration_s,
      expires_at: q.expires_at,
      polyline6: q.polyline6,
    });
  } catch (e) {
    if (e instanceof RoutingNotConfigured) {
      console.error("quote-create: ROUTING_URL is not set (OSRM not deployed)");
      return fail(503, "routing_not_configured", "Delivery fees are not available yet. Road maps are still being set up.");
    }
    const msg = (e as Error).message ?? "";
    if (msg.includes("pickup_outside_service_area")) return fail(422, "pickup_outside_service_area", OUTSIDE.pickup);
    if (msg.includes("dropoff_outside_service_area")) return fail(422, "dropoff_outside_service_area", OUTSIDE.dropoff);
    const known = ruleError(msg);
    if (known) return known;
    if (msg.includes("distance_out_of_range")) return fail(422, "too_far", "This trip is too far for delivery.");
    console.error(`quote-create failed: ${msg}`);
    return fail(503, "routing_busy", "Delivery fee check is busy. Try again in a minute.");
  }
});
