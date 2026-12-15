# Rider Assignment & SLA Timing System — Implementation Plan

**Document Version:** 2.0
**Project:** Byahe365 Food Delivery
**Updated:** June 2026
**Status:** Ready for Development

---

## Table of Contents

1. [Overview](#overview)
2. [Section A — Food App (food-backend Supabase project)](#section-a--food-app)
3. [Section B — Gateway App (this app)](#section-b--gateway-app)
4. [Section C — Location & Distance: OpenStreetMap Stack](#section-c--location--distance-openstreetmap-stack)

---

## Overview

Two interconnected systems built on top of the existing Byahe365 food order infrastructure.

### System 1: Rider Assignment (Three-Tier Fallback)

When an order hits `ready` status:

1. **Auto-Assign** — Score all online riders in the same city. Offer the best match a 30-second accept window. If declined or timed out, offer the next. If the list is exhausted, escalate.
2. **Open Pool** — Order enters a city-wide visible pool. Any online rider can grab it.
3. **Admin Last-Mile** — Admin dashboard shows unassigned orders and can assign any rider (online, offline, or queued).

**Scoring formula:**
```
score = 100 - (distance_km × 15) + (idle_minutes × 1) - (active_orders × 30) + (rating × 5)
```

### System 2: SLA Timing & Breach Alerts

Every order gets a `sla_log` JSON blob tracking four phases with deadlines. A background job checks all active orders every 60 seconds. When any phase misses its deadline, every online admin gets a push notification.

| Phase | SLA Window | Starts When |
|---|---|---|
| Merchant Acceptance | 5 minutes | Order created |
| Preparation | Merchant-chosen (est_prep_minutes) | Order accepted |
| Rider Assignment | 5 minutes | Order ready |
| Delivery | Distance ETA (OSRM-computed) | Rider assigned |

---

## Section A — Food App

> Work done in the **food-backend** Supabase project (`ztzqepzshdulmmeoknng`).
> The food-backend is a fully separate Supabase project with its own database, edge functions, and service role key.
> The rider sub-app (see Section B note) hits this backend.

### A1. Do I need a new sub-app for riders?

**Short answer: Yes — a dedicated Rider sub-app.**

The rider experience is fundamentally different from the customer or merchant experience:
- Riders need GPS background tracking (not a web feature)
- Riders need real-time push notifications for order offers with a countdown timer
- Riders interact with a completely different flow (accept/decline/grab/navigate)
- The existing AppShell/persona switcher in this gateway app is too heavy for what a rider needs on the road

**Recommendation:** Build a lightweight Rider PWA (separate Vite app) or a React Native app later. For MVP, a separate route group `/rider/*` inside this gateway app is acceptable — but keep the rider screens isolated so they can be extracted later without rework.

The gateway app handles **authentication and identity** for riders (same Byahe ID, same JWT). The food-backend handles all **order and assignment logic**. The rider app is just a UI shell that calls food-backend edge functions.

---

### A2. New Database Tables (food-backend)

#### `riders`

```sql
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
  created_at          timestamptz DEFAULT now(),
  updated_at          timestamptz DEFAULT now()
);

CREATE INDEX idx_riders_city_status  ON riders (city_psgc, status);
CREATE INDEX idx_riders_location     ON riders (last_lat, last_lng);
CREATE INDEX idx_riders_last_seen    ON riders (last_seen_at DESC);
```

**Key design notes:**
- `active_order_count` is denormalized — updated atomically on every assign/complete to keep scoring fast without a subquery.
- `city_psgc` filters assignment pools to same-city riders only.
- Riders whose `last_seen_at` is older than 5 minutes are treated as stale and excluded from auto-assign.

---

#### `rider_assignments`

Audit trail of every assignment attempt for every order.

```sql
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
```

---

#### `sla_breaches`

Append-only log of every SLA breach. Used for admin analytics and compliance audits.

```sql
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
```

---

#### Column additions to `orders`

```sql
-- SLA lifecycle tracking blob
ALTER TABLE orders ADD COLUMN sla_log jsonb DEFAULT '{}';

-- Assignment state (null = normal, 'open_pool' = escalated)
ALTER TABLE orders ADD COLUMN assignment_state text
  CHECK (assignment_state IN ('auto_assign', 'open_pool', 'admin_manual'));

-- Delivery distance and ETA (set at assignment time)
ALTER TABLE orders ADD COLUMN delivery_distance_km numeric(6,2);
ALTER TABLE orders ADD COLUMN delivery_eta_minutes int;
```

**`sla_log` JSON structure:**
```json
{
  "phases": {
    "merchant_acceptance": {
      "started_at": "2026-06-27T10:30:00Z",
      "deadline_at": "2026-06-27T10:35:00Z",
      "completed_at": "2026-06-27T10:32:15Z",
      "sla_minutes": 5,
      "breached": false
    },
    "preparation": {
      "started_at": "2026-06-27T10:32:15Z",
      "deadline_at": "2026-06-27T10:42:15Z",
      "completed_at": null,
      "sla_minutes": 10,
      "breached": false
    },
    "rider_assignment": {
      "started_at": "2026-06-27T10:41:00Z",
      "deadline_at": "2026-06-27T10:46:00Z",
      "completed_at": null,
      "sla_minutes": 5,
      "breached": false
    },
    "delivery": {
      "started_at": null,
      "deadline_at": null,
      "completed_at": null,
      "sla_minutes": null,
      "breached": false
    }
  },
  "total_eta_minutes": 51,
  "cycle_started_at": "2026-06-27T10:30:00Z",
  "cycle_completed_at": null,
  "total_cycle_minutes": null
}
```

---

### A3. New Edge Functions (food-backend)

All functions live in `supabase/food-backend/functions/`. All use the same JWT verification pattern already established in `order-create`.

---

#### `rider-location-update`

Called by the rider app every 10–30 seconds while active.

**Method:** `POST`

**Body:**
```json
{ "latitude": 14.5951, "longitude": 121.0259, "status": "online" }
```

**Logic:**
1. Verify JWT has `delivery_rider` role
2. Update `riders` row: `last_lat`, `last_lng`, `last_seen_at`, `status` (if provided)
3. Return current active order details (if any) so the rider app can show navigation info without a separate request

---

#### `rider-assignment-trigger`

Called by `merchant-order-status` immediately after transitioning an order to `ready`.

**Method:** `POST`

**Body:**
```json
{ "order_id": "uuid" }
```

**Logic:**
1. Initialize `sla_log.phases.rider_assignment` (started_at = now, deadline = now + 5 min)
2. Set `assignment_state = 'auto_assign'`
3. Query all riders where: `city_psgc` matches delivery city, `status = 'online'`, `active_order_count < 3`, `last_seen_at > now - 5 min`
4. For each rider, compute distance using OSRM (see Section C). Score each rider.
5. Sort by score descending. Take top 5 candidates.
6. For each candidate in order:
   - Insert `rider_assignments` row with `outcome = 'pending'`, `accept_deadline = now + 30s`
   - Push notification to rider (FCM or Supabase Realtime channel `rider:{byahe_id}:offers`)
   - Wait 30 seconds for `rider-respond` to update the row
   - If still `pending` after deadline: mark `outcome = 'timeout'`, continue to next candidate
7. If all candidates exhausted:
   - Set `assignment_state = 'open_pool'`
   - Emit to Realtime channel `pool:{city_psgc}` so all online riders in the city can see it
8. If open pool times out (60s with no grab): push notification to all online admins

**Idempotency:** If order already has `assignment_state = 'assigned'`, return early.

---

#### `rider-respond`

Called by the rider app when they accept or decline a 30-second offer.

**Method:** `POST`

**Body:**
```json
{ "assignment_id": "uuid", "response": "accept" }
```

**Logic:**
- Accept: mark assignment `outcome = 'accepted'`, transition order to `assigned`, increment rider `active_order_count`, initialize `sla_log.phases.delivery` with OSRM-computed ETA
- Decline: mark `outcome = 'declined'`, trigger next candidate (call `rider-assignment-trigger` continuation)
- After deadline: ignore (assignment already marked `timeout`)

---

#### `rider-grab-order`

Called by a rider claiming an order from the open pool.

**Method:** `POST`

**Body:**
```json
{ "order_id": "uuid" }
```

**Logic:**
1. Verify JWT is `delivery_rider` role
2. Verify `assignment_state = 'open_pool'` — 409 if already grabbed (race condition)
3. Insert `rider_assignments` row with `tier = 'open_pool'`, `outcome = 'manual_grab'`
4. Transition order to `assigned`, set `assignment_state = null`
5. Initialize delivery SLA phase with OSRM ETA
6. Increment rider's `active_order_count`
7. Emit removal from pool channel

---

#### `rider-order-update`

Called by the rider to transition their active order: `assigned → on_the_way → delivered`.

**Method:** `POST`

**Body:**
```json
{ "order_id": "uuid", "status": "on_the_way" }
```

**Logic:**
- Verify the JWT's `byahe_id` matches the `rider_name` on the order
- Allowed transitions: `assigned → on_the_way`, `on_the_way → delivered`
- On `delivered`: decrement `active_order_count`, set `sla_log.cycle_completed_at` and `total_cycle_minutes`

---

#### `rider-open-pool`

Returns the list of orders currently in open pool for the rider's city.

**Method:** `GET`

**Query params:** none (city inferred from rider's `city_psgc`)

**Returns:**
```json
{
  "orders": [
    {
      "id": "uuid",
      "restaurant_name": "string",
      "restaurant_address": "string",
      "delivery_address_short": "string",
      "distance_km": 2.4,
      "earning": 85,
      "items_count": 3,
      "pool_since": "ISO"
    }
  ]
}
```

---

#### `admin-assign-rider`

Allows admin to manually assign any rider (online, offline, or queued) to any unassigned order.

**Method:** `POST`

**Body:**
```json
{ "order_id": "uuid", "rider_byahe_id": "string", "notes": "optional" }
```

**Logic:**
1. Verify JWT has admin role
2. Insert `rider_assignments` row with `tier = 'admin_manual'`, `outcome = 'admin_assigned'`
3. Transition order to `assigned`
4. Increment rider `active_order_count`
5. Push notification to rider: "You have been assigned order #XYZ (admin assigned)"
6. Write audit log entry

---

#### `rider-list` (admin)

Returns all riders, optionally filtered, for admin assignment dashboard.

**Method:** `GET`

**Query params:** `city_psgc`, `status`, `limit`, `offset`

**Returns:** Array of rider objects with `status`, `rating`, `active_order_count`, `capacity_available`, `last_seen_at`, `last_lat`, `last_lng`

---

#### `sla-monitor`

Background job that detects SLA breaches and sends admin notifications. Called two ways:
1. Inline: on every `merchant-order-status` transition
2. Scheduled: Supabase `pg_cron` every 60 seconds

**Method:** `POST`

**Body:** `{ "order_id": "uuid" }` (optional — if omitted, scans all active orders)

**Logic:**
1. Query all active orders where a phase `deadline_at` has passed but `completed_at` is null and `breached = false`
2. For each match:
   - Update `sla_log.phases[X].breached = true` via `jsonb_set`
   - Insert row into `sla_breaches`
   - Push notification to all users with admin role
3. Return breach summary

---

#### Modifications to existing functions

| Function | Change |
|---|---|
| `order-create` | Initialize `sla_log` with `merchant_acceptance` phase on insert |
| `merchant-order-status` (accepted) | Set `sla_log.phases.merchant_acceptance.completed_at`, initialize `preparation` phase using `est_prep_minutes` |
| `merchant-order-status` (ready) | Set `preparation.completed_at`, initialize `rider_assignment` phase, call `rider-assignment-trigger` |
| `merchant-order-status` (delivered) | Set `delivery.completed_at`, compute `total_cycle_minutes` |

---

### A4. Rider Sub-App Screens (UI — within Gateway or standalone PWA)

These are the screens needed for the **rider persona**. For MVP they can live in this gateway app under `/rider/*` with a new persona nav. For production they should be a standalone PWA or React Native app.

| Screen | Route | Description |
|---|---|---|
| Rider Home | `/rider` | Online/offline toggle, earnings today, active order shortcut |
| Assignment Offer | Modal or full-screen | 30-second countdown, order details, Accept/Decline |
| Open Pool | `/rider/pool` | List of available orders in city, Grab button |
| Active Delivery | `/rider/delivery/:id` | Navigate to pickup, mark picked up, navigate to customer, mark delivered |
| Delivery History | `/rider/history` | Past deliveries, earnings, ratings received |

---

### A5. Implementation Sequence (food-backend)

1. **DB migration** — `riders`, `rider_assignments`, `sla_breaches` tables + `orders` column additions
2. **`rider-location-update`** — simplest function, needed for everything else
3. **`sla-monitor`** + pg_cron schedule
4. **Modify `order-create`** to initialize `sla_log`
5. **Modify `merchant-order-status`** to update SLA phases on each transition + call `rider-assignment-trigger` on `ready`
6. **`rider-assignment-trigger`** (most complex — do after OSRM is wired up, Section C)
7. **`rider-respond`**, **`rider-grab-order`**, **`rider-order-update`**
8. **`rider-open-pool`**, **`rider-list`**, **`admin-assign-rider`**
9. **Rider sub-app screens**

---

## Section B — Gateway App

> Work done in **this app** (`/tmp/cc-agent/68022508/project`).
> The gateway app handles identity, roles, and the shell. It does not touch order logic directly.

### B1. New Role: `delivery_rider`

The `delivery_rider` role needs to be added to the gateway's role system so riders can:
- Log in and receive a JWT with `delivery_rider` in the roles array
- Have their Byahe ID synced to the food-backend's `riders` table
- Be enrolled via the existing partner application flow

**Changes needed:**

**`src/components/AppShell.tsx`**
- Add `RIDER_NAV` constant with nav items: Home, Pool, Active, History, Profile
- Add `delivery_rider` entry to `PERSONA_NAV` map
- Add badge for rider mode (similar to merchant/organizer badges)

**`src/lib/AuthContext.tsx`** (or wherever personas are derived)
- Add `delivery_rider` as a recognized persona

**`App.tsx`**
- Add `RIDER_ROUTES` block: `/rider`, `/rider/pool`, `/rider/delivery/:id`, `/rider/history`
- Add `RiderRoute` guard (same pattern as `MerchantRoute`) that checks `activePersona === 'delivery_rider'`
- Add `resolveRiderDynamic` for `/rider/delivery/:id`

**`src/pages/rider/`** (new folder)
- `RiderHomePage.tsx`
- `RiderPoolPage.tsx`
- `RiderDeliveryPage.tsx`
- `RiderHistoryPage.tsx`

**`src/lib/riderApi.ts`** (new file)
- `updateLocation(lat, lng, status)` → calls food-backend `rider-location-update`
- `respondToOffer(assignmentId, response)` → calls `rider-respond`
- `grabOrder(orderId)` → calls `rider-grab-order`
- `updateOrderStatus(orderId, status)` → calls `rider-order-update`
- `getOpenPool()` → calls `rider-open-pool`
- `getDeliveryHistory()` → calls a new list endpoint

---

### B2. Admin Dashboard Extensions

New admin routes and pages for the rider/SLA system.

**`App.tsx`**
- Add to `ADMIN_ROUTES`:
  - `/admin/orders-live` → `AdminLiveOrdersPage`
  - `/admin/riders` → `AdminRidersPage`
  - `/admin/assignments` → `AdminAssignmentsPage`

**`src/admin/AdminShell.tsx`**
- Add nav items: "Live Orders", "Riders", "Assignments" under the Food section

**New admin pages:**

| File | Purpose |
|---|---|
| `src/admin/AdminLiveOrdersPage.tsx` | Real-time order table with SLA health indicators (green/yellow/red). Realtime subscription to `orders_sla_updates` channel. |
| `src/admin/AdminOrderDetailPage.tsx` | Extends order view with SLA timeline component. Shows per-phase timing. Manual Assign button if rider assignment is stuck. |
| `src/admin/AdminRidersPage.tsx` | Full rider list with status, rating, active orders, last seen. Quick-assign UI. |
| `src/admin/AdminAssignmentsPage.tsx` | Assignment history log. Tier breakdown chart. Auto-assign vs. pool vs. admin rates. |

**Reusable component: `SlaTimeline`**
- Placed in `src/components/SlaTimeline.tsx`
- Takes `sla_log` JSON as prop
- Renders a vertical stepper with phase names, timestamps, deadlines, and breach indicators
- Used in both admin order detail and (potentially) the customer-facing OrderTrackingPage

---

### B3. Notification Badge (Admin)

The existing notification bell icon in `AppShell.tsx` header can be extended with a red badge count for active SLA breaches. This requires:

- A polling call (every 60s) or Supabase Realtime subscription to a breach count
- Badge count stored in a context or local state in `AppShell`
- When admin is on any page and a breach happens, the bell pulses/shows count

This is low complexity — just add a `useEffect` + poll to the admin shell.

---

### B4. Partner Application: Rider Enrollment

The existing partner application flow (`/partner-apply` → admin review → role assignment) already handles role granting. For the rider role specifically:

- Add `delivery_rider` as a selectable partner type in `src/pages/ProfilePage.tsx` (the "Become a Partner" flow)
- When admin approves a `delivery_rider` application:
  - The `assign-role` edge function (gateway) grants the role
  - A new `rider-sync` edge function (food-backend) creates a row in the food-backend's `riders` table using the byahe_id
  - This mirrors the `user-sync` pattern already used for food-backend user mirroring

**New food-backend edge function needed: `rider-sync`**
- Called by gateway `assign-role` after granting `delivery_rider` role
- Creates or updates row in food-backend `riders` table
- Sets initial `city_psgc` from the rider's KYC address (from gateway profile)

---

## Section C — Location & Distance: OpenStreetMap Stack

> Google Maps is replaced entirely with open-source, self-hostable alternatives.
> No API keys required. No per-request billing. No quota limits.

### C1. The Stack

| Need | Tool | How |
|---|---|---|
| Distance & travel time (road network) | **OSRM** (Open Source Routing Machine) | Public demo API or self-hosted Docker container |
| Geocoding (address → lat/lng) | **Nominatim** (OpenStreetMap) | Public demo API or self-hosted |
| Map display (rider/customer/admin) | **Leaflet.js** + **OpenStreetMap tiles** | npm package `leaflet`, tiles from `tile.openstreetmap.org` |
| Static map preview (order confirm) | **Staticmap** (OpenStreetMap-based) | `staticmap.openstreetmap.de` endpoint |

---

### C2. Distance & ETA: OSRM

OSRM computes **road-network distance and travel time** — much more accurate than haversine (straight-line) for delivery ETAs, especially in urban areas with one-way streets.

**Public demo endpoint (for development):**
```
http://router.project-osrm.org/route/v1/driving/{lng1},{lat1};{lng2},{lat2}?overview=false
```

**Response:**
```json
{
  "routes": [{
    "distance": 4200.5,
    "duration": 720.3
  }]
}
```
- `distance`: meters
- `duration`: seconds

**Convert to usable values:**
```
distance_km = distance / 1000
eta_minutes = ceil(duration / 60)
```

**Usage in `rider-assignment-trigger`:**
For each rider, call OSRM with: `rider.last_lng,rider.last_lat;restaurant.longitude,restaurant.latitude`
This gives distance from rider to pickup point. Use `distance_km` in the scoring formula.

For the delivery ETA (used in `sla_log.phases.delivery`):
Call OSRM with: `restaurant.longitude,restaurant.latitude;delivery.longitude,delivery.latitude`
This gives ETA from restaurant to customer.

**For production (self-hosted):**
- Deploy OSRM with Philippine OSM data extract from Geofabrik (`philippines-latest.osm.pbf`)
- Host on a small VPS (2 CPU / 4GB RAM handles PH data fine)
- Replace public endpoint URL with `OSRM_BASE_URL` env var
- Preprocessing: `osrm-extract + osrm-partition + osrm-customize` (MLD algorithm)

**Fallback (if OSRM is unavailable):**
Use haversine formula for straight-line distance. Add 35% to account for road factor:
```
distance_km = haversine(lat1, lng1, lat2, lng2) × 1.35
eta_minutes = ceil((distance_km / 30) × 60)  // 30 km/h avg urban speed
```

---

### C3. OSRM Table API (Batch Distance for Scoring)

When scoring multiple riders at once, use OSRM's Table API (formerly called Distance Matrix) to get all distances in one HTTP call:

**Endpoint:**
```
GET /table/v1/driving/{lng_rider1},{lat_rider1};{lng_rider2},{lat_rider2};{lng_restaurant},{lat_restaurant}?sources=0;1&destinations=2
```

This returns a matrix of durations in seconds. One call for N riders vs. N separate calls. For 5–10 riders this is a single HTTP request.

**In `rider-assignment-trigger`:**
```
sources = rider coordinates (indices 0..N)
destinations = [restaurant coordinate (index N)]
→ matrix[i][0] = travel seconds from rider i to restaurant
```

---

### C4. Map Display: Leaflet + OpenStreetMap Tiles

For any screen that needs a map (order tracking, rider navigation, admin live orders):

**Install:**
```
npm install leaflet
```

**Tile URL (free, no API key):**
```
https://{s}.tile.openstreetmap.org/{z}/{x}/{y}.png
```

**Attribution required by OSM license:**
```
© OpenStreetMap contributors
```

**Usage in React:**

```tsx
import L from 'leaflet';
import 'leaflet/dist/leaflet.css';

// In a useEffect after mount:
const map = L.map('map-container').setView([lat, lng], 15);
L.tileLayer('https://{s}.tile.openstreetmap.org/{z}/{x}/{y}.png', {
  attribution: '© OpenStreetMap contributors'
}).addTo(map);
```

**Screens that benefit from a map:**
- `OrderTrackingPage.tsx` — show rider dot moving toward customer
- `RiderDeliveryPage.tsx` — show both pickup and dropoff markers with route line
- `AdminLiveOrdersPage.tsx` — optional: city-level dot map of active orders
- `AdminRidersPage.tsx` — show rider locations on map

---

### C5. Geocoding: Nominatim

If you ever need to convert an address string to lat/lng (not currently required since PSGC + user-entered lat/lng handles this), use Nominatim:

**Endpoint:**
```
GET https://nominatim.openstreetmap.org/search?q={address}&format=json&limit=1
```

**Required header:** `User-Agent: Byahe365/1.0 (contact@byahe365.com)` (Nominatim policy)

**Note:** For production volume, self-host Nominatim or use a paid OSM-compatible geocoding service (Pelias, Geocode.maps.co). The public Nominatim endpoint has rate limits (1 req/sec).

Since PSGC + address fields + lat/lng are already captured at restaurant setup and delivery address entry, geocoding is not on the critical path.

---

### C6. Rider Location Display (Customer-Facing)

The existing `OrderTrackingPage.tsx` shows a text-based status timeline. To add a live map showing the rider's position:

1. Add `leaflet` dependency
2. In `OrderTrackingPage`, poll `order-detail` every 10s (already done for status) — extend it to return `rider_lat`, `rider_lng`
3. Update a Leaflet marker position on each poll response
4. The food-backend `order-detail` function needs to join `riders` table to return current rider coordinates (only when status is `on_the_way`)

---

### C7. Environment Variables

Replace the Google Maps key with OSRM config:

**Food-backend edge function secrets:**
```
OSRM_BASE_URL=http://router.project-osrm.org  (dev) or https://osrm.byahe365.com (prod)
```

**No API key required for OSRM.**

If using the public Nominatim endpoint for any geocoding:
```
NOMINATIM_USER_AGENT=Byahe365/1.0
```

---

### C8. Scoring Formula — Updated for OSRM

The scoring formula is unchanged. Only the distance source changes:

```
score = 100 - (osrm_distance_km × 15) + (idle_minutes × 1) - (active_orders × 30) + (rating × 5)
```

OSRM gives road-network distance, which is more accurate than haversine. The `× 15` penalty per km remains the same — it already accounts for the fact that road distance is longer than straight-line.

**Example with OSRM distances:**

| Rider | OSRM Distance | Idle | Orders | Rating | Score |
|---|---|---|---|---|---|
| Rider A | 2.1 km | 15 min | 0 | 4.9 | `100 - 31.5 + 15 - 0 + 24.5 = 108.0` |
| Rider B | 3.5 km | 5 min | 1 | 4.2 | `100 - 52.5 + 5 - 30 + 21.0 = 43.5` |
| Rider C | 1.8 km | 30 min | 2 | 3.8 | `100 - 27.0 + 30 - 60 + 19.0 = 62.0` |

**Assignment order:** Rider A → Rider C → Rider B

---

### C9. Production Self-Hosting Checklist (OSRM)

For when public API rate limits become a concern:

```
1. Provision VPS: 2 vCPU, 4GB RAM (PH data ~600MB RAM after preprocessing)
2. Download PH data: wget https://download.geofabrik.de/asia/philippines-latest.osm.pbf
3. Docker run:
   docker run -t -v /data:/data osrm/osrm-backend osrm-extract \
     -p /opt/car.lua /data/philippines-latest.osm.pbf
   docker run -t -v /data:/data osrm/osrm-backend osrm-partition /data/philippines-latest.osrm
   docker run -t -v /data:/data osrm/osrm-backend osrm-customize /data/philippines-latest.osrm
   docker run -t -i -p 5000:5000 -v /data:/data osrm/osrm-backend \
     osrm-routed --algorithm mld /data/philippines-latest.osrm
4. Point OSRM_BASE_URL to http://<vps-ip>:5000
5. Update OSM data monthly (re-run steps 2-3 during low-traffic window)
```

---

## Risk & Open Questions

**Q: Should the rider app be a separate PWA now or later?**
For MVP, `/rider/*` routes inside the gateway app is fine. Plan for extraction after launch. Keep all rider screens in `src/pages/rider/` so the move is a folder copy.

**Q: How do we handle rider going offline mid-delivery?**
`rider-location-update` heartbeat stops. After 5 minutes with no update, admin is notified. Admin can reassign or contact rider. The order stays in `on_the_way` state — it doesn't auto-rollback.

**Q: OSRM public API for production?**
The public OSRM demo endpoint is for development only (`max 1 req/s, no SLA`). Self-host before going live. It's a one-time 30-minute setup.

**Q: What if OSRM returns no route (unreachable)?**
Fall back to haversine × 1.35 multiplier. Log the fallback. This could mean the rider is in a different island — add a sanity check: if haversine distance > 50 km, exclude the rider from the pool.

**Q: Rider capacity — how many concurrent orders?**
Default cap is 3. Make this configurable per-rider in the `riders` table (`max_capacity` column, default 3). Riders doing e-bike delivery in dense areas may take more; motorcycle riders less.

---

*End of Plan — v2.0*
