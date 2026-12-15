# OSRM & Leaflet Implementation Guide

**Document Version:** 1.0  
**Project:** Byahe365 Food Delivery  
**Created:** June 2026  
**Covers:** Section C from rider_assignment_plan.md — split into food backend and gateway app work

---

## OSRM_BASE_URL — Secret Value & Where to Set It

### What the secret does

`OSRM_BASE_URL` is the base URL of an OSRM (Open Source Routing Machine) instance. It is called **server-side** from Deno edge functions in the food backend to compute road-network distances and travel times between GPS coordinates. It replaces Google Maps Distance Matrix API entirely.

### Where to set it

This secret belongs in the **food-backend Supabase project** (the sub-app), NOT in the gateway.

```
Supabase Dashboard
  → Select the food-backend project (ztzqepzshdulmmeoknng)
  → Edge Functions (left sidebar)
  → Manage secrets
  → Add new secret:
      Name:  OSRM_BASE_URL
      Value: https://router.project-osrm.org
```

### Dev value (use now — free, no API key)

```
OSRM_BASE_URL=https://router.project-osrm.org
```

This is the public OSRM demo server maintained by the OSRM project. It covers the entire world including the Philippines. **Limitations:** ~1 request/second, no SLA, no uptime guarantee. Good for development and early testing only.

To verify it works, paste this in a browser or curl:
```
https://router.project-osrm.org/route/v1/driving/121.0359,14.5547;121.0500,14.5800?overview=false
```
Expected response: `{"code":"Ok","routes":[{"distance":3241.8,"duration":480.2,...}]}`

### Production value (self-hosted, required before launch)

Run OSRM on a VPS with Philippine OSM data. One-time 30-minute setup.

**Server size:** 2 vCPU, 4 GB RAM is enough for the Philippines dataset (~600 MB after preprocessing).

**Steps:**
```bash
# 1. Download Philippine OSM data
wget https://download.geofabrik.de/asia/philippines-latest.osm.pbf -P /data

# 2. Preprocess (run once; takes ~10 minutes)
docker run -t -v /data:/data osrm/osrm-backend osrm-extract -p /opt/car.lua /data/philippines-latest.osm.pbf
docker run -t -v /data:/data osrm/osrm-backend osrm-partition /data/philippines-latest.osrm
docker run -t -v /data:/data osrm/osrm-backend osrm-customize /data/philippines-latest.osrm

# 3. Run the server (keep running, add to systemd or docker-compose)
docker run -d -p 5000:5000 -v /data:/data osrm/osrm-backend \
  osrm-routed --algorithm mld /data/philippines-latest.osrm
```

Then set the secret:
```
OSRM_BASE_URL=http://<your-vps-ip>:5000
```

Put the VPS behind a reverse proxy (nginx + Let's Encrypt) and use HTTPS:
```
OSRM_BASE_URL=https://osrm.byahe365.com
```

**Update OSM data:** Re-run the preprocessing steps monthly during a low-traffic window. Road networks in PH don't change dramatically week to week.

---

## Section C-1: Food Backend Sub-App Implementation Prompt

> Paste this prompt (with the codebase context) to an AI agent working on the food backend Supabase project.

---

### Prompt for Food Backend Sub-App

You are implementing the rider assignment and SLA timing system for the Byahe365 food delivery backend. The backend is a Supabase project with Deno edge functions.

**Existing patterns to follow (read these files first):**
- `supabase/food-backend/functions/order-create/index.ts` — JWT verification pattern, supabase client, json() helper, corsHeaders
- `supabase/food-backend/functions/merchant-order-status/index.ts` — status transition pattern

**All functions use this exact boilerplate:**
```typescript
import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "jsr:@supabase/supabase-js@2";
import { verify } from "https://deno.land/x/djwt@v3.0.0/mod.ts";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Methods": "GET, POST, PUT, DELETE, OPTIONS",
  "Access-Control-Allow-Headers": "Content-Type, Authorization, X-Client-Info, Apikey",
};

const supabase = createClient(
  Deno.env.get("SUPABASE_URL")!,
  Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!
);

async function verifyToken(req: Request) {
  const auth = req.headers.get("Authorization") ?? "";
  const token = auth.replace("Bearer ", "").trim();
  if (!token) throw new Error("Missing token");
  const secret = Deno.env.get("BYAHE_JWT_SECRET")!;
  const key = await crypto.subtle.importKey(
    "raw", new TextEncoder().encode(secret),
    { name: "HMAC", hash: "SHA-256" }, false, ["verify"]
  );
  const payload = await verify(token, key);
  return payload as { sub: string; byahe_id: string; roles: string[] };
}
```

---

#### Step 1: Database Migration

Run this migration in the food-backend Supabase project (SQL editor or migration file):

```sql
-- ── Riders ────────────────────────────────────────────────────────────────────
CREATE TABLE riders (
  id                  uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  byahe_id            text UNIQUE NOT NULL,
  display_name        text NOT NULL,
  phone               text NOT NULL,
  avatar_url          text,
  rating              numeric(3,2) NOT NULL DEFAULT 5.00
    CHECK (rating >= 0 AND rating <= 5),
  total_deliveries    int NOT NULL DEFAULT 0,
  total_ratings_count int NOT NULL DEFAULT 0,
  status              text NOT NULL DEFAULT 'offline'
    CHECK (status IN ('online', 'offline', 'busy')),
  last_lat            numeric(9,7),
  last_lng            numeric(10,7),
  last_seen_at        timestamptz,
  active_order_count  int NOT NULL DEFAULT 0,
  city_psgc           text NOT NULL DEFAULT '',
  max_capacity        int NOT NULL DEFAULT 3,
  created_at          timestamptz DEFAULT now(),
  updated_at          timestamptz DEFAULT now()
);

CREATE INDEX idx_riders_city_status  ON riders (city_psgc, status);
CREATE INDEX idx_riders_location     ON riders (last_lat, last_lng)
  WHERE last_lat IS NOT NULL;
CREATE INDEX idx_riders_last_seen    ON riders (last_seen_at DESC);

ALTER TABLE riders ENABLE ROW LEVEL SECURITY;
CREATE POLICY "service_all_riders" ON riders FOR ALL TO service_role USING (true) WITH CHECK (true);

-- ── Rider Assignments ────────────────────────────────────────────────────────
CREATE TABLE rider_assignments (
  id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  order_id          uuid NOT NULL REFERENCES orders(id) ON DELETE CASCADE,
  rider_byahe_id    text NOT NULL,
  offered_at        timestamptz NOT NULL DEFAULT now(),
  accept_deadline   timestamptz NOT NULL,
  responded_at      timestamptz,
  outcome           text NOT NULL DEFAULT 'pending'
    CHECK (outcome IN (
      'pending', 'accepted', 'declined', 'timeout',
      'manual_grab', 'admin_assigned', 'cancelled'
    )),
  tier              text NOT NULL DEFAULT 'auto_assign'
    CHECK (tier IN ('auto_assign', 'open_pool', 'admin_manual')),
  rank              int,
  score             numeric(8,2),
  distance_km       numeric(6,2),
  created_at        timestamptz DEFAULT now()
);

CREATE INDEX idx_rider_asgn_order   ON rider_assignments (order_id);
CREATE INDEX idx_rider_asgn_rider   ON rider_assignments (rider_byahe_id);
CREATE INDEX idx_rider_asgn_outcome ON rider_assignments (outcome);
CREATE INDEX idx_rider_asgn_created ON rider_assignments (created_at DESC);

ALTER TABLE rider_assignments ENABLE ROW LEVEL SECURITY;
CREATE POLICY "service_all_assignments" ON rider_assignments FOR ALL TO service_role USING (true) WITH CHECK (true);

-- ── SLA Breaches ─────────────────────────────────────────────────────────────
CREATE TABLE sla_breaches (
  id               uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  order_id         uuid NOT NULL REFERENCES orders(id) ON DELETE CASCADE,
  phase            text NOT NULL
    CHECK (phase IN ('merchant_acceptance', 'preparation', 'rider_assignment', 'delivery')),
  deadline_at      timestamptz NOT NULL,
  breached_at      timestamptz NOT NULL,
  minutes_overdue  int NOT NULL,
  created_at       timestamptz DEFAULT now()
);

CREATE INDEX idx_sla_breaches_order   ON sla_breaches (order_id);
CREATE INDEX idx_sla_breaches_phase   ON sla_breaches (phase);
CREATE INDEX idx_sla_breaches_created ON sla_breaches (created_at DESC);

ALTER TABLE sla_breaches ENABLE ROW LEVEL SECURITY;
CREATE POLICY "service_all_breaches" ON sla_breaches FOR ALL TO service_role USING (true) WITH CHECK (true);

-- ── Orders table additions ────────────────────────────────────────────────────
ALTER TABLE orders ADD COLUMN IF NOT EXISTS sla_log jsonb DEFAULT '{}';
ALTER TABLE orders ADD COLUMN IF NOT EXISTS assignment_state text
  CHECK (assignment_state IN ('auto_assign', 'open_pool', 'admin_manual'));
ALTER TABLE orders ADD COLUMN IF NOT EXISTS delivery_distance_km numeric(6,2);
ALTER TABLE orders ADD COLUMN IF NOT EXISTS delivery_eta_minutes int;

CREATE INDEX idx_orders_sla_active ON orders (status)
  WHERE status IN ('pending', 'accepted', 'preparing', 'ready', 'assigned', 'on_the_way');

CREATE INDEX idx_orders_ready ON orders (status, ready_at)
  WHERE status = 'ready';
```

---

#### Step 2: Shared OSRM Module

Create `supabase/food-backend/functions/_shared/osrm.ts`:

```typescript
const BASE = Deno.env.get("OSRM_BASE_URL") ?? "https://router.project-osrm.org";

export interface OsrmResult {
  distance_km: number;
  duration_sec: number;
}

/**
 * Get road-network distance and travel time between two points.
 * Returns null on any failure (fallback to haversine caller-side).
 */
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

/**
 * Batch distance lookup: many sources → one destination.
 * Returns array of travel seconds indexed by source, or null on failure.
 * Uses OSRM Table API — one HTTP call for N riders.
 */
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
    // durations[i][0] = seconds from source i to the single destination
    return (data.durations as number[][] ?? []).map((row) => row[0]);
  } catch {
    return null;
  }
}

/** Straight-line distance in km (Haversine formula). */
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

/**
 * ETA fallback when OSRM is unavailable.
 * Applies 1.35x road factor over straight-line distance at 30 km/h urban speed.
 */
export function haversineEtaMinutes(distanceKm: number): number {
  return Math.ceil((distanceKm * 1.35) / 30 * 60);
}

/** Convert OSRM duration_sec to minutes (ceiling). */
export function secToMinutes(sec: number): number {
  return Math.ceil(sec / 60);
}
```

---

#### Step 3: Shared SLA Module

Create `supabase/food-backend/functions/_shared/sla.ts`:

```typescript
export interface SlaPhase {
  started_at: string | null;
  deadline_at: string | null;
  completed_at: string | null;
  sla_minutes: number | null;
  breached: boolean;
}

export interface SlaLog {
  phases: {
    merchant_acceptance?: SlaPhase;
    preparation?: SlaPhase;
    rider_assignment?: SlaPhase;
    delivery?: SlaPhase;
  };
  total_eta_minutes: number | null;
  cycle_started_at: string | null;
  cycle_completed_at: string | null;
  total_cycle_minutes: number | null;
}

export function makePhase(startedAt: string, slaMinutes: number): SlaPhase {
  const started = new Date(startedAt);
  const deadline = new Date(started.getTime() + slaMinutes * 60000);
  return {
    started_at: started.toISOString(),
    deadline_at: deadline.toISOString(),
    completed_at: null,
    sla_minutes: slaMinutes,
    breached: false,
  };
}

export function completePhase(phase: SlaPhase, completedAt: string): SlaPhase {
  return { ...phase, completed_at: completedAt };
}

/** Initial sla_log set at order creation. */
export function initSlaLog(now: string): SlaLog {
  return {
    phases: {
      merchant_acceptance: makePhase(now, 5),
    },
    total_eta_minutes: 40,  // rough estimate; recalculated at each phase
    cycle_started_at: now,
    cycle_completed_at: null,
    total_cycle_minutes: null,
  };
}
```

---

#### Step 4: Modify `order-create`

After inserting the order, initialize `sla_log`. Add this code right before the `return json({ order: ... })` line:

```typescript
// Initialize SLA log
const now = new Date().toISOString();
const slaLog = initSlaLog(now);
await supabase.from("orders").update({ sla_log: slaLog }).eq("id", order.id);
```

Import at top of file:
```typescript
import { initSlaLog } from "../_shared/sla.ts";
```

---

#### Step 5: Modify `merchant-order-status`

This is the most important modification. The function needs to:
1. Update `sla_log` phases on each status transition
2. Call `rider-assignment-trigger` when transitioning to `ready`

Replace the existing `merchant-order-status/index.ts` with the following (keep all existing logic, add the SLA and trigger sections):

Key additions after `const now = new Date().toISOString()`:

```typescript
// ── SLA phase transitions ─────────────────────────────────────────────────────
const currentSlaLog: SlaLog = order.sla_log ?? { phases: {}, cycle_started_at: now, cycle_completed_at: null, total_eta_minutes: null, total_cycle_minutes: null };

if (status === "accepted") {
  // Complete merchant_acceptance phase
  if (currentSlaLog.phases.merchant_acceptance) {
    currentSlaLog.phases.merchant_acceptance = completePhase(currentSlaLog.phases.merchant_acceptance, now);
  }
  // Start preparation phase
  const prepMins = Number(est_prep_minutes) || 15;
  currentSlaLog.phases.preparation = makePhase(now, prepMins);
  updates.sla_log = currentSlaLog;
}

if (status === "ready") {
  // Complete preparation phase
  if (currentSlaLog.phases.preparation) {
    currentSlaLog.phases.preparation = completePhase(currentSlaLog.phases.preparation, now);
  }
  // Start rider_assignment phase (5 min SLA)
  currentSlaLog.phases.rider_assignment = makePhase(now, 5);
  updates.sla_log = currentSlaLog;
  updates.assignment_state = "auto_assign";
}

if (status === "delivered") {
  if (currentSlaLog.phases.delivery) {
    currentSlaLog.phases.delivery = completePhase(currentSlaLog.phases.delivery, now);
  }
  currentSlaLog.cycle_completed_at = now;
  const cycleStarted = currentSlaLog.cycle_started_at;
  if (cycleStarted) {
    currentSlaLog.total_cycle_minutes = Math.round(
      (new Date(now).getTime() - new Date(cycleStarted).getTime()) / 60000
    );
  }
  updates.sla_log = currentSlaLog;
}

updates.sla_log = currentSlaLog;

// ── Trigger rider assignment when order is ready ───────────────────────────
if (status === "ready") {
  const triggerUrl = `${Deno.env.get("SUPABASE_URL")}/functions/v1/rider-assignment-trigger`;
  // Fire-and-forget — do not await, do not block the response
  fetch(triggerUrl, {
    method: "POST",
    headers: {
      "Content-Type": "application/json",
      "Authorization": `Bearer ${Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")}`,
    },
    body: JSON.stringify({ order_id: order.id }),
  }).catch(() => {});
}
```

Imports to add:
```typescript
import { SlaLog, makePhase, completePhase } from "../_shared/sla.ts";
```

---

#### Step 6: New Edge Functions

Create each function at `supabase/food-backend/functions/<name>/index.ts`.
All follow the same boilerplate (corsHeaders, supabase client, verifyToken).

---

##### `rider-location-update`

**Purpose:** Rider heartbeat — updates GPS position and returns current active order.

**Auth:** Any valid JWT (rider role preferred but not enforced — the rider table lookup handles identity).

```typescript
// POST body: { latitude: number, longitude: number, status?: "online"|"offline"|"busy" }
// Response: { success: true, active_order: RiderDelivery | null }

const { latitude, longitude, status: newStatus } = await req.json();

const updates: Record<string, unknown> = {
  last_lat: latitude,
  last_lng: longitude,
  last_seen_at: new Date().toISOString(),
  updated_at: new Date().toISOString(),
};
if (newStatus) updates.status = newStatus;

const { data: rider } = await supabase
  .from("riders")
  .update(updates)
  .eq("byahe_id", claims.byahe_id)
  .select()
  .single();

if (!rider) return json({ error: "Rider profile not found" }, 404);

// Return active order (if any) for navigation display
const { data: activeOrder } = await supabase
  .from("orders")
  .select("id, status, items, restaurant_id, delivery_address, est_prep_minutes, delivery_eta_minutes, delivery_distance_km")
  .eq("rider_name", claims.byahe_id)  // rider_name stores byahe_id
  .in("status", ["assigned", "on_the_way"])
  .single();

// If active order found, also fetch restaurant details
let active_order = null;
if (activeOrder) {
  const { data: restaurant } = await supabase
    .from("restaurants")
    .select("name, street_address, latitude, longitude")
    .eq("id", activeOrder.restaurant_id)
    .single();
  
  active_order = {
    order_id: activeOrder.id,
    status: activeOrder.status,
    restaurant_name: restaurant?.name ?? "Restaurant",
    restaurant_address: restaurant?.street_address ?? "",
    restaurant_lat: restaurant?.latitude ?? null,
    restaurant_lng: restaurant?.longitude ?? null,
    customer_name: activeOrder.delivery_address?.label ?? "Customer",
    customer_phone: activeOrder.delivery_address?.phone ?? "",
    delivery_address: activeOrder.delivery_address?.street ?? "",
    delivery_lat: activeOrder.delivery_address?.latitude ?? null,
    delivery_lng: activeOrder.delivery_address?.longitude ?? null,
    items_summary: (activeOrder.items as any[])
      ?.map((i: any) => `${i.quantity}x ${i.item_name}`)
      .join(", ") ?? "",
    earning: 85, // TODO: compute from delivery_fee share
    distance_km: activeOrder.delivery_distance_km ?? null,
    eta_minutes: activeOrder.delivery_eta_minutes ?? null,
    assigned_at: new Date().toISOString(),
  };
}

return json({ success: true, rider_id: rider.id, active_order });
```

---

##### `rider-profile`

**Purpose:** Get rider's own profile.

```typescript
// GET — no body
// Response: { rider: Rider }

const { data: rider } = await supabase
  .from("riders")
  .select("*")
  .eq("byahe_id", claims.byahe_id)
  .single();

if (!rider) return json({ error: "Rider profile not found" }, 404);
return json({ rider });
```

---

##### `rider-open-pool`

**Purpose:** List orders currently in the open pool for the rider's city.

```typescript
// GET — no body
// Response: { orders: PoolOrder[] }

// Get rider's city
const { data: rider } = await supabase
  .from("riders")
  .select("city_psgc, last_lat, last_lng")
  .eq("byahe_id", claims.byahe_id)
  .single();

if (!rider) return json({ error: "Rider profile not found" }, 404);

const { data: orders } = await supabase
  .from("orders")
  .select(`
    id, created_at, items, total, delivery_fee,
    delivery_address,
    restaurants!inner(name, street_address, city_psgc, latitude, longitude)
  `)
  .eq("assignment_state", "open_pool")
  .eq("restaurants.city_psgc", rider.city_psgc)
  .in("status", ["ready"]);

const poolOrders = (orders ?? []).map((o: any) => {
  const restaurant = o.restaurants;
  let distance_km: number | null = null;
  if (rider.last_lat && rider.last_lng && restaurant?.latitude && restaurant?.longitude) {
    distance_km = parseFloat(haversineKm(
      rider.last_lat, rider.last_lng,
      restaurant.latitude, restaurant.longitude
    ).toFixed(2));
  }
  return {
    id: o.id,
    restaurant_name: restaurant?.name ?? "Restaurant",
    restaurant_address: restaurant?.street_address ?? "",
    delivery_address_short: o.delivery_address?.street ?? "",
    distance_km,
    earning: Number(o.delivery_fee) * 0.7, // 70% of delivery fee to rider
    items_count: (o.items as any[])?.length ?? 0,
    pool_since: o.created_at,
  };
});

return json({ orders: poolOrders });
```

Import at top:
```typescript
import { haversineKm } from "../_shared/osrm.ts";
```

---

##### `rider-grab-order`

**Purpose:** Rider claims an order from the open pool (race-safe).

```typescript
// POST body: { order_id: string }
// Response: { success: true, message: string }

const { order_id } = await req.json();
if (!order_id) return json({ error: "order_id required" }, 400);

// Verify rider exists
const { data: rider } = await supabase.from("riders").select("id, byahe_id, city_psgc, last_lat, last_lng, active_order_count, max_capacity").eq("byahe_id", claims.byahe_id).single();
if (!rider) return json({ error: "Rider profile not found" }, 404);
if (rider.active_order_count >= rider.max_capacity) {
  return json({ error: "You have reached your maximum active order capacity" }, 400);
}

// Fetch order and verify it's in open pool — atomic update to prevent race condition
const { data: updated, error: updateErr } = await supabase
  .from("orders")
  .update({
    assignment_state: null,
    status: "assigned",
    assigned_at: new Date().toISOString(),
    rider_name: claims.byahe_id,
  })
  .eq("id", order_id)
  .eq("assignment_state", "open_pool")  // only updates if still in pool
  .eq("status", "ready")
  .select("*, restaurants!inner(name, street_address, latitude, longitude)")
  .single();

if (updateErr || !updated) {
  return json({ error: "Order is no longer available in the pool" }, 409);
}

// Create assignment record
const now = new Date().toISOString();
let distance_km: number | null = null;
const restaurant = (updated as any).restaurants;
if (rider.last_lat && rider.last_lng && restaurant?.latitude && restaurant?.longitude) {
  const osrmResult = await osrmRoute(rider.last_lng, rider.last_lat, restaurant.longitude, restaurant.latitude).catch(() => null);
  distance_km = osrmResult
    ? parseFloat(osrmResult.distance_km.toFixed(2))
    : parseFloat((haversineKm(rider.last_lat, rider.last_lng, restaurant.latitude, restaurant.longitude) * 1.35).toFixed(2));
}

// Compute delivery ETA (restaurant → delivery address)
const deliveryAddr = updated.delivery_address as any;
let etaMins = 30; // default
if (restaurant?.latitude && restaurant?.longitude && deliveryAddr?.latitude && deliveryAddr?.longitude) {
  const etaResult = await osrmRoute(restaurant.longitude, restaurant.latitude, deliveryAddr.longitude, deliveryAddr.latitude).catch(() => null);
  etaMins = etaResult
    ? Math.ceil(etaResult.duration_sec / 60)
    : haversineEtaMinutes(haversineKm(restaurant.latitude, restaurant.longitude, deliveryAddr.latitude, deliveryAddr.longitude));
}

await supabase.from("rider_assignments").insert({
  order_id,
  rider_byahe_id: claims.byahe_id,
  offered_at: now,
  accept_deadline: now,
  responded_at: now,
  outcome: "manual_grab",
  tier: "open_pool",
  distance_km,
});

// Initialize delivery SLA phase
const slaLog = updated.sla_log as any ?? { phases: {}, cycle_started_at: now };
if (slaLog.phases.rider_assignment) {
  slaLog.phases.rider_assignment.completed_at = now;
}
slaLog.phases.delivery = {
  started_at: now,
  deadline_at: new Date(Date.now() + etaMins * 60000).toISOString(),
  completed_at: null,
  sla_minutes: etaMins,
  breached: false,
};

await supabase.from("orders").update({
  sla_log: slaLog,
  delivery_distance_km: distance_km,
  delivery_eta_minutes: etaMins,
}).eq("id", order_id);

// Increment rider's active_order_count
await supabase.from("riders").update({
  active_order_count: rider.active_order_count + 1,
  status: "busy",
}).eq("byahe_id", claims.byahe_id);

return json({ success: true, message: "Order assigned to you. Head to pickup location." });
```

Imports:
```typescript
import { osrmRoute, haversineKm, haversineEtaMinutes } from "../_shared/osrm.ts";
```

---

##### `rider-respond`

**Purpose:** Rider accepts or declines a 30-second auto-assign offer.

```typescript
// POST body: { assignment_id: string, response: "accept" | "decline" }
// Response: { success: true, action_taken: string }

const { assignment_id, response } = await req.json();
if (!assignment_id || !["accept", "decline"].includes(response)) {
  return json({ error: "assignment_id and response (accept|decline) are required" }, 400);
}

const now = new Date().toISOString();

// Fetch the assignment — must be pending and not expired
const { data: assignment } = await supabase
  .from("rider_assignments")
  .select("*")
  .eq("id", assignment_id)
  .eq("rider_byahe_id", claims.byahe_id)
  .eq("outcome", "pending")
  .single();

if (!assignment) return json({ error: "Assignment not found or already responded" }, 404);

// Check deadline (auto-decline if expired)
if (new Date(now) > new Date(assignment.accept_deadline)) {
  await supabase.from("rider_assignments").update({ outcome: "timeout", responded_at: now }).eq("id", assignment_id);
  return json({ success: true, action_taken: "timeout_expired" });
}

if (response === "decline") {
  await supabase.from("rider_assignments").update({ outcome: "declined", responded_at: now }).eq("id", assignment_id);
  // The rider-assignment-trigger will handle finding the next candidate (it checks assignment records)
  return json({ success: true, action_taken: "declined" });
}

// Accept
// Atomically assign order (prevent race condition with pool grab)
const { data: updated, error: updateErr } = await supabase
  .from("orders")
  .update({ status: "assigned", assigned_at: now, rider_name: claims.byahe_id, assignment_state: null })
  .eq("id", assignment.order_id)
  .in("status", ["ready"])
  .select("*, restaurants!inner(latitude, longitude)")
  .single();

if (updateErr || !updated) {
  await supabase.from("rider_assignments").update({ outcome: "cancelled" }).eq("id", assignment_id);
  return json({ error: "Order is no longer available" }, 409);
}

await supabase.from("rider_assignments").update({ outcome: "accepted", responded_at: now }).eq("id", assignment_id);

// Compute delivery ETA and init delivery SLA phase
const deliveryAddr = updated.delivery_address as any;
const restaurant = (updated as any).restaurants;
let etaMins = 30;
if (restaurant?.latitude && restaurant?.longitude && deliveryAddr?.latitude && deliveryAddr?.longitude) {
  const etaResult = await osrmRoute(restaurant.longitude, restaurant.latitude, deliveryAddr.longitude, deliveryAddr.latitude).catch(() => null);
  etaMins = etaResult
    ? Math.ceil(etaResult.duration_sec / 60)
    : haversineEtaMinutes(haversineKm(restaurant.latitude, restaurant.longitude, deliveryAddr.latitude, deliveryAddr.longitude));
}

const slaLog = updated.sla_log as any ?? { phases: {} };
if (slaLog.phases.rider_assignment) slaLog.phases.rider_assignment.completed_at = now;
slaLog.phases.delivery = {
  started_at: now,
  deadline_at: new Date(Date.now() + etaMins * 60000).toISOString(),
  completed_at: null,
  sla_minutes: etaMins,
  breached: false,
};

await supabase.from("orders").update({
  sla_log: slaLog,
  delivery_eta_minutes: etaMins,
  delivery_distance_km: assignment.distance_km,
}).eq("id", assignment.order_id);

// Update rider stats
const { data: rider } = await supabase.from("riders").select("active_order_count").eq("byahe_id", claims.byahe_id).single();
await supabase.from("riders").update({
  active_order_count: (rider?.active_order_count ?? 0) + 1,
  status: "busy",
}).eq("byahe_id", claims.byahe_id);

return json({ success: true, action_taken: "assigned", order_id: assignment.order_id });
```

---

##### `rider-order-update`

**Purpose:** Rider transitions their active order: `assigned → on_the_way → delivered`.

```typescript
// POST body: { order_id: string, status: "on_the_way" | "delivered" }

const RIDER_TRANSITIONS: Record<string, string[]> = {
  assigned: ["on_the_way"],
  on_the_way: ["delivered"],
};

const { order_id, status } = await req.json();
const { data: order } = await supabase.from("orders").select("*").eq("id", order_id).eq("rider_name", claims.byahe_id).single();
if (!order) return json({ error: "Order not found or not assigned to you" }, 404);

const allowed = RIDER_TRANSITIONS[order.status] ?? [];
if (!allowed.includes(status)) return json({ error: `Cannot transition from ${order.status} to ${status}` }, 400);

const now = new Date().toISOString();
const updates: Record<string, unknown> = { status };
if (status === "on_the_way") updates.on_the_way_at = now;
if (status === "delivered") {
  updates.delivered_at = now;
  // Decrement rider active count
  const { data: rider } = await supabase.from("riders").select("active_order_count").eq("byahe_id", claims.byahe_id).single();
  const newCount = Math.max(0, (rider?.active_order_count ?? 1) - 1);
  await supabase.from("riders").update({
    active_order_count: newCount,
    status: newCount > 0 ? "busy" : "online",
    total_deliveries: supabase.rpc("increment", { row_id: rider?.id }),
  }).eq("byahe_id", claims.byahe_id);
  
  // Complete delivery SLA phase
  const slaLog = order.sla_log as any ?? { phases: {} };
  if (slaLog.phases.delivery) slaLog.phases.delivery.completed_at = now;
  slaLog.cycle_completed_at = now;
  if (slaLog.cycle_started_at) {
    slaLog.total_cycle_minutes = Math.round(
      (new Date(now).getTime() - new Date(slaLog.cycle_started_at).getTime()) / 60000
    );
  }
  updates.sla_log = slaLog;
}

const { data: updated, error } = await supabase.from("orders").update(updates).eq("id", order_id).select().single();
if (error) throw error;
return json({ success: true, order: updated });
```

---

##### `rider-history`

**Purpose:** Return rider's completed deliveries.

```typescript
// GET
const { data: orders } = await supabase
  .from("orders")
  .select("id, status, items, delivery_address, delivery_distance_km, delivery_eta_minutes, delivery_fee, assigned_at, delivered_at, restaurants!inner(name, street_address)")
  .eq("rider_name", claims.byahe_id)
  .eq("status", "delivered")
  .order("delivered_at", { ascending: false })
  .limit(100);

const deliveries = (orders ?? []).map((o: any) => ({
  order_id: o.id,
  status: o.status,
  restaurant_name: o.restaurants?.name ?? "Restaurant",
  restaurant_address: o.restaurants?.street_address ?? "",
  delivery_address: o.delivery_address?.street ?? "",
  delivery_lat: o.delivery_address?.latitude ?? null,
  delivery_lng: o.delivery_address?.longitude ?? null,
  items_summary: (o.items as any[])?.map((i: any) => `${i.quantity}x ${i.item_name}`).join(", ") ?? "",
  earning: Number(o.delivery_fee) * 0.7,
  distance_km: o.delivery_distance_km ?? null,
  eta_minutes: o.delivery_eta_minutes ?? null,
  assigned_at: o.assigned_at,
}));

return json({ deliveries });
```

---

##### `rider-assignment-trigger`

**Purpose:** Core assignment engine. Called when an order transitions to `ready`. Scores all online riders using OSRM distances and offers the order in rank order.

```typescript
// POST body: { order_id: string }
// Internal use only — called from merchant-order-status

const { order_id } = await req.json();

// Idempotency check
const { data: order } = await supabase.from("orders").select("*, restaurants!inner(latitude, longitude, city_psgc)").eq("id", order_id).single();
if (!order) return json({ error: "Order not found" }, 404);
if (!["ready"].includes(order.status)) return json({ action: "already_processed", order_id });

const restaurant = (order as any).restaurants;
const cityPsgc = restaurant?.city_psgc ?? order.delivery_address?.city_psgc;

// Get available riders in the same city
const fiveMinAgo = new Date(Date.now() - 5 * 60000).toISOString();
const { data: riders } = await supabase
  .from("riders")
  .select("id, byahe_id, display_name, last_lat, last_lng, active_order_count, rating, last_seen_at")
  .eq("city_psgc", cityPsgc)
  .eq("status", "online")
  .lt("active_order_count", 3)
  .gte("last_seen_at", fiveMinAgo);

if (!riders?.length) {
  // No riders available — escalate to open pool
  await supabase.from("orders").update({ assignment_state: "open_pool" }).eq("id", order_id);
  return json({ action: "escalated_to_open_pool", order_id });
}

// Batch OSRM distance (all riders → restaurant in one call)
const ridersWithLocation = riders.filter((r) => r.last_lat && r.last_lng);
let durationsSeconds: number[] | null = null;

if (ridersWithLocation.length > 0 && restaurant?.latitude && restaurant?.longitude) {
  durationsSeconds = await osrmTable(
    ridersWithLocation.map((r) => ({ lng: r.last_lng!, lat: r.last_lat! })),
    { lng: restaurant.longitude, lat: restaurant.latitude }
  );
}

// Score each rider
const scored = ridersWithLocation.map((rider, idx) => {
  let distKm: number;
  if (durationsSeconds?.[idx] != null) {
    // Convert travel time to approximate km (30 km/h urban)
    distKm = (durationsSeconds![idx] / 3600) * 30;
  } else {
    distKm = haversineKm(rider.last_lat!, rider.last_lng!, restaurant.latitude, restaurant.longitude) * 1.35;
  }
  const idleMinutes = rider.last_seen_at
    ? Math.floor((Date.now() - new Date(rider.last_seen_at).getTime()) / 60000)
    : 0;
  const score = 100 - (distKm * 15) + (idleMinutes * 1) - (rider.active_order_count * 30) + (rider.rating * 5);
  return { rider, distKm, score };
});

scored.sort((a, b) => b.score - a.score);
const top = scored.slice(0, 5); // offer to top 5 candidates

// Insert pending assignment records for all top candidates
const now = new Date().toISOString();
const acceptDeadline = new Date(Date.now() + 30000).toISOString();

for (let i = 0; i < top.length; i++) {
  const { rider, distKm, score } = top[i];
  await supabase.from("rider_assignments").insert({
    order_id,
    rider_byahe_id: rider.byahe_id,
    offered_at: now,
    accept_deadline: acceptDeadline,
    outcome: "pending",
    tier: "auto_assign",
    rank: i + 1,
    score: parseFloat(score.toFixed(2)),
    distance_km: parseFloat(distKm.toFixed(2)),
  });

  // TODO: Send push notification to rider via FCM or Supabase Realtime
  // channel: `rider:${rider.byahe_id}:offers`
}

return json({
  action: "offered",
  order_id,
  candidates: top.length,
  top_rider: top[0]?.rider.display_name ?? null,
});
```

Imports:
```typescript
import { osrmTable, haversineKm } from "../_shared/osrm.ts";
```

---

##### `admin-assign-rider`

**Purpose:** Admin manually assigns any rider to an unassigned order.

```typescript
// POST body: { order_id: string, rider_byahe_id: string, notes?: string }
// Requires admin role

if (!claims.roles.some((r) => ["super_admin", "admin_manager", "admin_executive"].includes(r))) {
  return json({ error: "Forbidden" }, 403);
}

const { order_id, rider_byahe_id, notes } = await req.json();
const now = new Date().toISOString();

const { data: rider } = await supabase.from("riders").select("*").eq("byahe_id", rider_byahe_id).single();
if (!rider) return json({ error: "Rider not found" }, 404);

const { data: order } = await supabase.from("orders").select("*, restaurants!inner(latitude, longitude)").eq("id", order_id).single();
if (!order) return json({ error: "Order not found" }, 404);
if (!["pending", "ready"].includes(order.status)) return json({ error: "Order cannot be manually assigned in its current state" }, 400);

// Compute delivery ETA
const restaurant = (order as any).restaurants;
const deliveryAddr = order.delivery_address as any;
let etaMins = 30;
if (restaurant?.latitude && restaurant?.longitude && deliveryAddr?.latitude && deliveryAddr?.longitude) {
  const etaResult = await osrmRoute(restaurant.longitude, restaurant.latitude, deliveryAddr.longitude, deliveryAddr.latitude).catch(() => null);
  etaMins = etaResult
    ? Math.ceil(etaResult.duration_sec / 60)
    : haversineEtaMinutes(haversineKm(restaurant.latitude, restaurant.longitude, deliveryAddr.latitude, deliveryAddr.longitude));
}

// Update SLA log
const slaLog = order.sla_log as any ?? { phases: {} };
if (slaLog.phases.rider_assignment) slaLog.phases.rider_assignment.completed_at = now;
slaLog.phases.delivery = {
  started_at: now,
  deadline_at: new Date(Date.now() + etaMins * 60000).toISOString(),
  completed_at: null,
  sla_minutes: etaMins,
  breached: false,
};

await supabase.from("orders").update({
  status: "assigned",
  assigned_at: now,
  rider_name: rider_byahe_id,
  assignment_state: null,
  sla_log: slaLog,
  delivery_eta_minutes: etaMins,
}).eq("id", order_id);

await supabase.from("rider_assignments").insert({
  order_id,
  rider_byahe_id,
  offered_at: now,
  accept_deadline: now,
  responded_at: now,
  outcome: "admin_assigned",
  tier: "admin_manual",
  notes,
});

await supabase.from("riders").update({
  active_order_count: rider.active_order_count + 1,
  status: "busy",
}).eq("byahe_id", rider_byahe_id);

return json({ success: true, message: "Rider assigned and notified." });
```

---

##### `rider-list` (admin)

```typescript
// GET ?city_psgc=xxx&status=online&limit=50&offset=0
// Requires admin role

if (!claims.roles.some((r) => ["super_admin","admin_manager","admin_executive"].includes(r))) {
  return json({ error: "Forbidden" }, 403);
}
const url = new URL(req.url);
const cityPsgc = url.searchParams.get("city_psgc");
const status = url.searchParams.get("status");
const limit = parseInt(url.searchParams.get("limit") ?? "50");
const offset = parseInt(url.searchParams.get("offset") ?? "0");

let query = supabase.from("riders").select("*", { count: "exact" }).range(offset, offset + limit - 1).order("status").order("rating", { ascending: false });
if (cityPsgc) query = query.eq("city_psgc", cityPsgc);
if (status) query = query.eq("status", status);

const { data: riders, count } = await query;
return json({ riders: riders ?? [], total_count: count ?? 0 });
```

---

##### `rider-assignments` (admin)

```typescript
// GET ?limit=100&offset=0
// Requires admin role

const url = new URL(req.url);
const limit = parseInt(url.searchParams.get("limit") ?? "100");
const offset = parseInt(url.searchParams.get("offset") ?? "0");

const { data: assignments, count } = await supabase
  .from("rider_assignments")
  .select("*", { count: "exact" })
  .order("created_at", { ascending: false })
  .range(offset, offset + limit - 1);

return json({ assignments: assignments ?? [], total_count: count ?? 0 });
```

---

##### `admin-live-orders`

```typescript
// GET
// Requires admin role

const { data: orders } = await supabase
  .from("orders")
  .select("id, status, customer_byahe_id, created_at, sla_log, assignment_state, rider_name, total, delivery_address, restaurants!inner(name)")
  .in("status", ["pending","accepted","preparing","ready","assigned","on_the_way"])
  .order("created_at", { ascending: false });

const result = (orders ?? []).map((o: any) => ({
  ...o,
  restaurant_name: o.restaurants?.name ?? "Restaurant",
}));

return json({ orders: result });
```

---

##### `sla-monitor`

```typescript
// POST body: { order_id?: string }  (omit to scan all active orders)
// Internal — called by pg_cron every 60 seconds

const body = await req.json().catch(() => ({}));
const targetOrderId = body.order_id;
const now = new Date();

let query = supabase
  .from("orders")
  .select("id, sla_log, status")
  .in("status", ["pending","accepted","preparing","ready","assigned","on_the_way"]);
if (targetOrderId) query = query.eq("id", targetOrderId);

const { data: orders } = await query;
const breaches: Array<{ order_id: string; phase: string; minutes_overdue: number }> = [];

for (const order of orders ?? []) {
  const slaLog = order.sla_log as any;
  if (!slaLog?.phases) continue;
  let updated = false;

  for (const [phase, p] of Object.entries(slaLog.phases) as Array<[string, any]>) {
    if (!p?.started_at || p.completed_at || p.breached) continue;
    if (!p.deadline_at) continue;
    const deadline = new Date(p.deadline_at);
    if (now > deadline) {
      const minsOverdue = Math.round((now.getTime() - deadline.getTime()) / 60000);
      slaLog.phases[phase].breached = true;
      updated = true;
      breaches.push({ order_id: order.id, phase, minutes_overdue: minsOverdue });
      // Insert breach record
      await supabase.from("sla_breaches").upsert({
        order_id: order.id,
        phase,
        deadline_at: p.deadline_at,
        breached_at: now.toISOString(),
        minutes_overdue: minsOverdue,
      }, { onConflict: "order_id,phase" });
    }
  }
  if (updated) {
    await supabase.from("orders").update({ sla_log: slaLog }).eq("id", order.id);
  }
}

// TODO: Send push notifications to admins for breaches
// Use Supabase Realtime broadcast or FCM

return json({ checked_orders: orders?.length ?? 0, breached_orders: breaches.length, breaches });
```

**Set up pg_cron in Supabase SQL editor (food-backend project):**
```sql
-- Enable pg_cron if not already enabled
CREATE EXTENSION IF NOT EXISTS pg_cron;

-- Schedule SLA monitor every 60 seconds
SELECT cron.schedule(
  'sla-monitor-job',
  '* * * * *',
  $$
    SELECT net.http_post(
      url := current_setting('app.settings.supabase_url') || '/functions/v1/sla-monitor',
      headers := '{"Content-Type": "application/json", "Authorization": "Bearer ' || current_setting('app.settings.service_role_key') || '"}',
      body := '{}'
    );
  $$
);
```

---

#### Step 7: Edge Function Secrets Required (food-backend project)

Set these in: Supabase Dashboard → food-backend project → Edge Functions → Manage Secrets

```
OSRM_BASE_URL           = https://router.project-osrm.org
BYAHE_JWT_SECRET        = <same secret as gateway app>
SUPABASE_URL            = (auto-populated by Supabase)
SUPABASE_SERVICE_ROLE_KEY = (auto-populated by Supabase)
```

---

## Section C-2: Gateway App (This App) Implementation Prompt

> Paste this prompt with the gateway codebase context to add Leaflet maps to the rider and customer screens.

---

### Prompt for Gateway App (Leaflet Maps)

You are adding interactive maps to the Byahe365 gateway app (a React + Vite + TypeScript PWA). The existing app uses inline styles (no CSS modules or Tailwind). All UI follows these constants: `GREEN = "#0F5C4D"`, `ORANGE = "#F7941D"`.

The app already has:
- `src/pages/food/OrderTrackingPage.tsx` — customer order tracking
- `src/pages/rider/RiderDeliveryPage.tsx` — rider active delivery

**Objective:** Add a Leaflet map to both pages using OpenStreetMap tiles. No Google Maps, no API keys.

---

#### Step 1: Install dependencies

```bash
npm install leaflet
npm install --save-dev @types/leaflet
```

Add the Leaflet CSS to `src/index.css` (or `index.html`):
```css
@import 'leaflet/dist/leaflet.css';
```

Fix Leaflet default icon paths (known Vite issue — add to `src/main.tsx` or a setup file):
```typescript
import L from 'leaflet';
import iconUrl from 'leaflet/dist/images/marker-icon.png';
import iconShadow from 'leaflet/dist/images/marker-shadow.png';

L.Icon.Default.mergeOptions({
  iconUrl,
  shadowUrl: iconShadow,
  iconRetinaUrl: iconUrl,
});
```

---

#### Step 2: Create `src/components/DeliveryMap.tsx`

This is a reusable Leaflet map component used by both OrderTrackingPage and RiderDeliveryPage.

```typescript
import { useEffect, useRef } from "react";
import L from "leaflet";

const GREEN = "#0F5C4D";
const ORANGE = "#F7941D";

interface Marker {
  lat: number;
  lng: number;
  label: string;
  color: "green" | "orange" | "blue";
}

interface DeliveryMapProps {
  height?: number;
  markers: Marker[];
  riderLat?: number | null;
  riderLng?: number | null;
}

function coloredIcon(color: string, letter: string) {
  return L.divIcon({
    className: "",
    html: `
      <div style="
        width: 32px; height: 32px; border-radius: 50% 50% 50% 0;
        transform: rotate(-45deg);
        background: ${color};
        box-shadow: 0 3px 8px rgba(0,0,0,0.25);
        display: flex; align-items: center; justify-content: center;
      ">
        <span style="
          transform: rotate(45deg);
          color: white; font-size: 13px; font-weight: 900;
          font-family: 'Plus Jakarta Sans', sans-serif;
          line-height: 1;
        ">${letter}</span>
      </div>
    `,
    iconSize: [32, 32],
    iconAnchor: [16, 32],
  });
}

function riderIcon() {
  return L.divIcon({
    className: "",
    html: `
      <div style="
        width: 36px; height: 36px; border-radius: 50%;
        background: ${ORANGE};
        border: 3px solid white;
        box-shadow: 0 4px 12px rgba(247,148,29,0.5);
        display: flex; align-items: center; justify-content: center;
      ">
        <i class="fa-solid fa-person-biking" style="color: white; font-size: 14px;"></i>
      </div>
    `,
    iconSize: [36, 36],
    iconAnchor: [18, 18],
  });
}

const COLOR_MAP: Record<string, string> = {
  green: GREEN,
  orange: ORANGE,
  blue: "#3b82f6",
};

export default function DeliveryMap({ height = 220, markers, riderLat, riderLng }: DeliveryMapProps) {
  const containerRef = useRef<HTMLDivElement>(null);
  const mapRef = useRef<L.Map | null>(null);
  const riderMarkerRef = useRef<L.Marker | null>(null);

  useEffect(() => {
    if (!containerRef.current || mapRef.current) return;

    const center: [number, number] = markers.length > 0
      ? [markers[0].lat, markers[0].lng]
      : [14.5995, 120.9842]; // Manila default

    const map = L.map(containerRef.current, { zoomControl: true, attributionControl: true }).setView(center, 14);
    mapRef.current = map;

    L.tileLayer("https://{s}.tile.openstreetmap.org/{z}/{x}/{y}.png", {
      attribution: "© <a href='https://www.openstreetmap.org/copyright'>OpenStreetMap</a>",
      maxZoom: 18,
    }).addTo(map);

    // Add static markers
    const latlngs: [number, number][] = [];
    markers.forEach((m) => {
      const color = COLOR_MAP[m.color] ?? GREEN;
      const letter = m.label.charAt(0).toUpperCase();
      L.marker([m.lat, m.lng], { icon: coloredIcon(color, letter) })
        .addTo(map)
        .bindPopup(`<b>${m.label}</b>`);
      latlngs.push([m.lat, m.lng]);
    });

    // Add rider marker if available
    if (riderLat != null && riderLng != null) {
      const rm = L.marker([riderLat, riderLng], { icon: riderIcon() }).addTo(map);
      riderMarkerRef.current = rm;
      latlngs.push([riderLat, riderLng]);
    }

    // Fit map to show all markers
    if (latlngs.length > 1) {
      map.fitBounds(L.latLngBounds(latlngs), { padding: [40, 40] });
    }

    return () => {
      map.remove();
      mapRef.current = null;
    };
  }, []);

  // Update rider marker position when it changes
  useEffect(() => {
    if (riderLat == null || riderLng == null || !mapRef.current) return;
    if (riderMarkerRef.current) {
      riderMarkerRef.current.setLatLng([riderLat, riderLng]);
    } else {
      const rm = L.marker([riderLat, riderLng], { icon: riderIcon() }).addTo(mapRef.current);
      riderMarkerRef.current = rm;
    }
  }, [riderLat, riderLng]);

  return (
    <div
      ref={containerRef}
      style={{
        width: "100%",
        height,
        borderRadius: 0,
        overflow: "hidden",
        zIndex: 0,
      }}
    />
  );
}
```

---

#### Step 3: Update `OrderTrackingPage.tsx`

Read the existing `src/pages/food/OrderTrackingPage.tsx` file first.

Add the map below the status timeline when the order is in `assigned` or `on_the_way` status and the restaurant has coordinates:

```typescript
import DeliveryMap from "../../components/DeliveryMap";

// Inside the component, after fetching order details:
const showMap = ["assigned", "on_the_way"].includes(order.status);

// In JSX, add this section above or below the status steps:
{showMap && order.restaurant?.latitude && (
  <div style={{ marginTop: 0, borderTop: "1px solid #f1f5f9" }}>
    <DeliveryMap
      height={200}
      markers={[
        {
          lat: order.restaurant.latitude,
          lng: order.restaurant.longitude,
          label: order.restaurant.name,
          color: "green",
        },
        {
          lat: order.delivery_address.latitude,
          lng: order.delivery_address.longitude,
          label: "Your Location",
          color: "orange",
        },
      ]}
      riderLat={null}   // future: poll for rider lat/lng from order-detail
      riderLng={null}
    />
    <div style={{ padding: "10px 16px", fontSize: 11, color: "#94a3b8", display: "flex", alignItems: "center", gap: 5 }}>
      <i className="fa-solid fa-map" style={{ fontSize: 10 }} />
      Map powered by OpenStreetMap
    </div>
  </div>
)}
```

The `order-detail` food backend function also needs to return `rider_lat` and `rider_lng` (from the `riders` table join) when the order is in delivery. Extend the backend function to return these fields, then pass them to `riderLat` and `riderLng` props.

---

#### Step 4: Update `RiderDeliveryPage.tsx`

Read the existing `src/pages/rider/RiderDeliveryPage.tsx` file first.

Add the map between the status banner and the order detail cards. Show pickup and dropoff markers:

```typescript
import DeliveryMap from "../../components/DeliveryMap";

// Inside component JSX, after the status banner:
{delivery && delivery.restaurant_lat && delivery.delivery_lat && (
  <DeliveryMap
    height={200}
    markers={[
      {
        lat: delivery.restaurant_lat,
        lng: delivery.restaurant_lng!,
        label: delivery.restaurant_name,
        color: "green",
      },
      {
        lat: delivery.delivery_lat,
        lng: delivery.delivery_lng!,
        label: delivery.customer_name,
        color: "orange",
      },
    ]}
  />
)}
```

---

#### Step 5: Leaflet CSS attribution requirement

OpenStreetMap's license (ODbL) requires attribution on any public-facing map. The Leaflet attribution control (`© OpenStreetMap contributors`) must remain visible. Do NOT remove it with `attributionControl: false`.

---

#### Vite configuration note

Leaflet imports PNG icons from node_modules. If you get build errors about PNG imports, add to `vite.config.ts`:

```typescript
// vite.config.ts — assetsInclude already handles most cases
// If Leaflet icon resolution fails, add this to defineConfig:
optimizeDeps: {
  include: ["leaflet"],
},
```

---

## Environment Variables Summary

| Secret | Project | Value (Dev) | Where to Set |
|--------|---------|-------------|--------------|
| `OSRM_BASE_URL` | food-backend | `https://router.project-osrm.org` | Supabase → food-backend → Edge Functions → Secrets |
| `BYAHE_JWT_SECRET` | food-backend | Same value as gateway | Supabase → food-backend → Edge Functions → Secrets |
| `SUPABASE_URL` | food-backend | Auto-populated | Already set |
| `SUPABASE_SERVICE_ROLE_KEY` | food-backend | Auto-populated | Already set |

The gateway app (this project) does NOT need `OSRM_BASE_URL` — OSRM is called exclusively server-side from the food backend edge functions.

---

## Implementation Order

```
1. Run the DB migration (Step 1 in sub-app section)
2. Create _shared/osrm.ts and _shared/sla.ts
3. Modify order-create (add sla_log initialization)
4. Modify merchant-order-status (SLA updates + trigger call)
5. Deploy rider-location-update and rider-profile (simplest, needed for UI testing)
6. Deploy rider-open-pool and rider-grab-order
7. Deploy rider-respond, rider-order-update, rider-history
8. Deploy rider-assignment-trigger (needs OSRM working first — test OSRM_BASE_URL)
9. Deploy admin functions (rider-list, rider-assignments, admin-live-orders, admin-assign-rider)
10. Deploy sla-monitor + set up pg_cron schedule
11. Set OSRM_BASE_URL secret in food-backend Supabase project
12. Install leaflet in gateway app, create DeliveryMap component
13. Update OrderTrackingPage and RiderDeliveryPage with maps
```

---

*End of OSRM & Leaflet Implementation Guide*
