-- ============================================================
-- Byahe365 Food Backend — PSGC Geofencing Migration
-- Apply to the Food Supabase project AFTER base migration.sql
-- ============================================================

-- Remove all existing data (user decision: clean slate)
TRUNCATE order_items CASCADE;
TRUNCATE orders CASCADE;
TRUNCATE restaurants CASCADE;

-- ── Restaurants: replace municipality + address with PSGC + coordinates ──────

ALTER TABLE restaurants
  DROP COLUMN IF EXISTS municipality,
  DROP COLUMN IF EXISTS address;

ALTER TABLE restaurants
  ADD COLUMN IF NOT EXISTS region_psgc    text NOT NULL DEFAULT '',
  ADD COLUMN IF NOT EXISTS province_psgc  text NOT NULL DEFAULT '',
  ADD COLUMN IF NOT EXISTS city_psgc      text NOT NULL DEFAULT '',
  ADD COLUMN IF NOT EXISTS barangay_psgc  text NOT NULL DEFAULT '',
  ADD COLUMN IF NOT EXISTS street_address text NOT NULL DEFAULT '',
  ADD COLUMN IF NOT EXISTS latitude       numeric(10,7) NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS longitude      numeric(10,7) NOT NULL DEFAULT 0;

-- Drop old municipality index and replace with PSGC indexes
DROP INDEX IF EXISTS idx_restaurants_municipality;

CREATE INDEX IF NOT EXISTS idx_restaurants_city_psgc
  ON restaurants (city_psgc);
CREATE INDEX IF NOT EXISTS idx_restaurants_barangay_psgc
  ON restaurants (barangay_psgc);
CREATE INDEX IF NOT EXISTS idx_restaurants_lat_lng
  ON restaurants (latitude, longitude);

-- ── Orders: delivery_address JSONB shape enforced at edge-function level ──────
-- No column change needed — JSONB shape changes from:
--   { street, municipality, notes }
-- to:
--   { street, barangay_psgc, city_psgc, province_psgc, region_psgc,
--     latitude, longitude, notes }
-- Add a functional index on delivery barangay for geofencing queries:

CREATE INDEX IF NOT EXISTS idx_orders_delivery_barangay
  ON orders ((delivery_address->>'barangay_psgc'));

CREATE INDEX IF NOT EXISTS idx_orders_delivery_city
  ON orders ((delivery_address->>'city_psgc'));
