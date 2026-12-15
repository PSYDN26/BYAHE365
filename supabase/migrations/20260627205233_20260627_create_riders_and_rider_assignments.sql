/*
# Create riders and rider_assignments tables

## Purpose
These tables power the food delivery rider assignment system. Riders are approved
users with a KYC-verified identity who can accept and deliver food orders. When
an order becomes "ready", the system scores and ranks nearby online riders, inserts
assignment offer rows, and the rider app polls for pending offers to accept/decline.

## New Tables

### riders
Stores every approved rider's profile and real-time status.
- `id` – internal uuid primary key
- `byahe_id` – unique text identifier matching the core `users.byahe_id`
- `display_name` – rider's name shown to merchants and customers
- `phone` – contact number
- `city_psgc` – PSGC code of the city the rider operates in (used for matching)
- `status` – one of 'offline', 'online', 'busy'
- `last_lat` / `last_lng` – most recent GPS coordinates (updated by heartbeat)
- `last_seen_at` – timestamp of last GPS ping (used to exclude stale riders)
- `rating` – 1–5 float, starts at 5.0
- `total_deliveries` – lifetime delivery count
- `active_order_count` – current simultaneous active orders (max 3)
- `max_capacity` – configurable max simultaneous orders (default 3)
- `created_at` / `updated_at`

### rider_assignments
Records every offer made to a rider for a specific order, and the outcome.
- `id` – uuid primary key
- `order_id` – uuid of the order being offered
- `rider_byahe_id` – the rider who received the offer
- `offered_at` – when the offer was created
- `accept_deadline` – 30 seconds after `offered_at`; offer expires after this
- `responded_at` – when rider accepted/declined (null if not yet responded)
- `outcome` – pending | accepted | declined | timeout | manual_grab | admin_assigned | cancelled
- `tier` – auto_assign | open_pool | admin_manual
- `rank` – position in the scored candidate list (1 = best)
- `score` – numeric assignment score
- `distance_km` – distance from rider to restaurant at time of offer

## Security
- RLS enabled on both tables.
- Service role has full bypass (all edge functions use service_role key).
- No anon access — all reads/writes go through authenticated edge functions.

## Notes
1. These tables are queried by rider-* and admin-* edge functions deployed on this project.
2. `byahe_id` on riders must match `users.byahe_id` in the identity schema.
3. `rider_assignments.order_id` is an unconstrained text reference to the food orders table
   (which lives conceptually in the same project but may be a separate schema).
4. `last_seen_at` is used by rider-assignment-trigger to filter riders active in last 5 minutes.
5. This migration is idempotent — safe to re-run.
*/

-- ── riders ────────────────────────────────────────────────────────────────────

CREATE TABLE IF NOT EXISTS riders (
  id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  byahe_id          text UNIQUE NOT NULL,
  display_name      text NOT NULL DEFAULT '',
  phone             text NOT NULL DEFAULT '',
  city_psgc         text NOT NULL DEFAULT '',
  status            text NOT NULL DEFAULT 'offline'
    CHECK (status IN ('offline', 'online', 'busy')),
  last_lat          numeric(10,7),
  last_lng          numeric(10,7),
  last_seen_at      timestamptz,
  rating            numeric(3,2) NOT NULL DEFAULT 5.00,
  total_deliveries  int NOT NULL DEFAULT 0,
  active_order_count int NOT NULL DEFAULT 0,
  max_capacity      int NOT NULL DEFAULT 3,
  created_at        timestamptz DEFAULT now(),
  updated_at        timestamptz DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_riders_byahe_id   ON riders (byahe_id);
CREATE INDEX IF NOT EXISTS idx_riders_city_psgc  ON riders (city_psgc);
CREATE INDEX IF NOT EXISTS idx_riders_status     ON riders (status);
CREATE INDEX IF NOT EXISTS idx_riders_last_seen  ON riders (last_seen_at DESC);

ALTER TABLE riders ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "service_riders" ON riders;
CREATE POLICY "service_riders" ON riders FOR ALL TO service_role USING (true) WITH CHECK (true);

-- ── rider_assignments ─────────────────────────────────────────────────────────

CREATE TABLE IF NOT EXISTS rider_assignments (
  id               uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  order_id         uuid NOT NULL,
  rider_byahe_id   text NOT NULL,
  offered_at       timestamptz NOT NULL DEFAULT now(),
  accept_deadline  timestamptz NOT NULL,
  responded_at     timestamptz,
  outcome          text NOT NULL DEFAULT 'pending'
    CHECK (outcome IN ('pending','accepted','declined','timeout','manual_grab','admin_assigned','cancelled')),
  tier             text NOT NULL DEFAULT 'auto_assign'
    CHECK (tier IN ('auto_assign','open_pool','admin_manual')),
  rank             int,
  score            numeric(8,2),
  distance_km      numeric(8,2),
  created_at       timestamptz DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_ra_order_id        ON rider_assignments (order_id);
CREATE INDEX IF NOT EXISTS idx_ra_rider_byahe_id  ON rider_assignments (rider_byahe_id);
CREATE INDEX IF NOT EXISTS idx_ra_outcome         ON rider_assignments (outcome);
CREATE INDEX IF NOT EXISTS idx_ra_offered_at      ON rider_assignments (offered_at DESC);

ALTER TABLE rider_assignments ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "service_rider_assignments" ON rider_assignments;
CREATE POLICY "service_rider_assignments" ON rider_assignments FOR ALL TO service_role USING (true) WITH CHECK (true);

-- ── orders (food orders live here too since all functions use same project) ───
-- Only create if not already present from the food backend migration.

CREATE TABLE IF NOT EXISTS restaurants (
  id               uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  owner_byahe_id   text NOT NULL,
  slug             text UNIQUE NOT NULL,
  name             text NOT NULL,
  description      text,
  category         text NOT NULL DEFAULT 'other',
  cuisine_tags     text[] DEFAULT '{}',
  cover_url        text,
  logo_url         text,
  region_psgc      text NOT NULL DEFAULT '',
  province_psgc    text NOT NULL DEFAULT '',
  city_psgc        text NOT NULL DEFAULT '',
  barangay_psgc    text NOT NULL DEFAULT '',
  street_address   text NOT NULL DEFAULT '',
  latitude         numeric(10,7) NOT NULL DEFAULT 0,
  longitude        numeric(10,7) NOT NULL DEFAULT 0,
  operating_hours  jsonb NOT NULL DEFAULT '{}',
  status           text NOT NULL DEFAULT 'inactive'
    CHECK (status IN ('active','inactive','suspended')),
  created_at       timestamptz DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_restaurants_owner         ON restaurants (owner_byahe_id);
CREATE INDEX IF NOT EXISTS idx_restaurants_status        ON restaurants (status);
CREATE INDEX IF NOT EXISTS idx_restaurants_city_psgc     ON restaurants (city_psgc);
CREATE INDEX IF NOT EXISTS idx_restaurants_barangay_psgc ON restaurants (barangay_psgc);
CREATE INDEX IF NOT EXISTS idx_restaurants_lat_lng       ON restaurants (latitude, longitude);

ALTER TABLE restaurants ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "service_restaurants" ON restaurants;
CREATE POLICY "service_restaurants" ON restaurants FOR ALL TO service_role USING (true) WITH CHECK (true);

CREATE TABLE IF NOT EXISTS menu_categories (
  id            uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  restaurant_id uuid NOT NULL REFERENCES restaurants(id) ON DELETE CASCADE,
  name          text NOT NULL,
  sort_order    int NOT NULL DEFAULT 0
);
CREATE INDEX IF NOT EXISTS idx_menu_categories_restaurant ON menu_categories (restaurant_id);
ALTER TABLE menu_categories ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "service_menu_categories" ON menu_categories;
CREATE POLICY "service_menu_categories" ON menu_categories FOR ALL TO service_role USING (true) WITH CHECK (true);

CREATE TABLE IF NOT EXISTS menu_items (
  id            uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  restaurant_id uuid NOT NULL REFERENCES restaurants(id) ON DELETE CASCADE,
  category_id   uuid REFERENCES menu_categories(id) ON DELETE SET NULL,
  name          text NOT NULL,
  description   text,
  price         numeric(10,2) NOT NULL,
  image_url     text,
  is_available  boolean NOT NULL DEFAULT true,
  sort_order    int NOT NULL DEFAULT 0
);
CREATE INDEX IF NOT EXISTS idx_menu_items_restaurant ON menu_items (restaurant_id);
CREATE INDEX IF NOT EXISTS idx_menu_items_category   ON menu_items (category_id);
ALTER TABLE menu_items ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "service_menu_items" ON menu_items;
CREATE POLICY "service_menu_items" ON menu_items FOR ALL TO service_role USING (true) WITH CHECK (true);

CREATE TABLE IF NOT EXISTS orders (
  id                   uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  customer_byahe_id    text NOT NULL,
  restaurant_id        uuid NOT NULL REFERENCES restaurants(id),
  status               text NOT NULL DEFAULT 'pending'
    CHECK (status IN ('pending','accepted','preparing','ready','assigned','on_the_way','delivered','cancelled')),
  items                jsonb NOT NULL,
  subtotal             numeric(10,2) NOT NULL,
  delivery_fee         numeric(10,2) NOT NULL DEFAULT 49,
  total                numeric(10,2) NOT NULL,
  delivery_address     jsonb NOT NULL,
  special_instructions text,
  est_prep_minutes     int,
  rider_name           text,
  rider_phone          text,
  assignment_state     text,
  sla_log              jsonb,
  delivery_eta_minutes int,
  delivery_distance_km numeric(8,2),
  created_at           timestamptz DEFAULT now(),
  accepted_at          timestamptz,
  ready_at             timestamptz,
  assigned_at          timestamptz,
  on_the_way_at        timestamptz,
  delivered_at         timestamptz
);
CREATE INDEX IF NOT EXISTS idx_orders_customer       ON orders (customer_byahe_id);
CREATE INDEX IF NOT EXISTS idx_orders_restaurant     ON orders (restaurant_id, status);
CREATE INDEX IF NOT EXISTS idx_orders_created_at     ON orders (created_at DESC);
CREATE INDEX IF NOT EXISTS idx_orders_assignment     ON orders (assignment_state);
CREATE INDEX IF NOT EXISTS idx_orders_delivery_city  ON orders ((delivery_address->>'city_psgc'));

ALTER TABLE orders ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "service_orders" ON orders;
CREATE POLICY "service_orders" ON orders FOR ALL TO service_role USING (true) WITH CHECK (true);

CREATE TABLE IF NOT EXISTS order_items (
  id           uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  order_id     uuid NOT NULL REFERENCES orders(id) ON DELETE CASCADE,
  menu_item_id uuid REFERENCES menu_items(id) ON DELETE SET NULL,
  item_name    text NOT NULL,
  unit_price   numeric(10,2) NOT NULL,
  quantity     int NOT NULL,
  subtotal     numeric(10,2) NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_order_items_order ON order_items (order_id);
ALTER TABLE order_items ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "service_order_items" ON order_items;
CREATE POLICY "service_order_items" ON order_items FOR ALL TO service_role USING (true) WITH CHECK (true);
