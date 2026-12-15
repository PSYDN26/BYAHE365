/*
# Create Philippine Standard Geographic Code (PSGC) Reference Tables

## Purpose
Implements the centralized Philippine address reference system for Byahe365.
These tables are the single source of truth for all Philippine geographic data.
No sub-app may store its own copy of this data.

## New Tables

### regions
Stores all Philippine administrative regions.
- id: UUID primary key
- psgc_code: Official PSGC code (unique)
- name: Region name

### provinces
Stores all Philippine provinces, linked to a parent region.
- id: UUID primary key
- region_id: FK → regions.id
- psgc_code: Official PSGC code (unique)
- name: Province name

### cities
Stores all cities AND municipalities (distinguished by is_city flag).
- id: UUID primary key
- province_id: FK → provinces.id
- psgc_code: Official PSGC code (unique)
- name: City or municipality name
- is_city: true = chartered city, false = municipality

### barangays
Stores all barangays with full geo-coordinates and postal code.
- id: UUID primary key
- city_id: FK → cities.id
- psgc_code: Official PSGC code (unique)
- name: Barangay name
- postcode: Postal code
- latitude: Decimal latitude (numeric 10,7) — mandatory
- longitude: Decimal longitude (numeric 10,7) — mandatory

## Security
- RLS enabled on all four tables.
- anon and authenticated roles may SELECT (public geographic reference data).
- No INSERT / UPDATE / DELETE policies for clients.
- service_role bypasses RLS automatically and is used for data imports.

## Indexes
Optimized for cascading dropdown lookups and PSGC code resolution.
Includes composite (latitude, longitude) index on barangays for future geo queries.

## Notes
1. Seed data is intentionally empty — populate via official PSGC CSV import.
2. Barangay lat/lng sourced from OpenStreetMap Nominatim or PhilGIS.
3. Sub-apps store PSGC codes as stable references, not full address text.
4. PSGC codes are stable identifiers — if a name changes, only the reference
   table needs updating; all business records remain valid via their stored code.
*/

-- ============================================================
-- REGIONS
-- ============================================================
CREATE TABLE IF NOT EXISTS regions (
  id         uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  psgc_code  text UNIQUE NOT NULL,
  name       text NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE regions ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "psgc_regions_select" ON regions;
CREATE POLICY "psgc_regions_select" ON regions FOR SELECT
  TO anon, authenticated USING (true);

CREATE INDEX IF NOT EXISTS idx_regions_psgc_code ON regions (psgc_code);

-- ============================================================
-- PROVINCES
-- ============================================================
CREATE TABLE IF NOT EXISTS provinces (
  id         uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  region_id  uuid NOT NULL REFERENCES regions(id) ON DELETE CASCADE,
  psgc_code  text UNIQUE NOT NULL,
  name       text NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE provinces ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "psgc_provinces_select" ON provinces;
CREATE POLICY "psgc_provinces_select" ON provinces FOR SELECT
  TO anon, authenticated USING (true);

CREATE INDEX IF NOT EXISTS idx_provinces_region_id  ON provinces (region_id);
CREATE INDEX IF NOT EXISTS idx_provinces_psgc_code  ON provinces (psgc_code);

-- ============================================================
-- CITIES / MUNICIPALITIES
-- ============================================================
CREATE TABLE IF NOT EXISTS cities (
  id          uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  province_id uuid NOT NULL REFERENCES provinces(id) ON DELETE CASCADE,
  psgc_code   text UNIQUE NOT NULL,
  name        text NOT NULL,
  is_city     boolean NOT NULL DEFAULT false,
  created_at  timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE cities ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "psgc_cities_select" ON cities;
CREATE POLICY "psgc_cities_select" ON cities FOR SELECT
  TO anon, authenticated USING (true);

CREATE INDEX IF NOT EXISTS idx_cities_province_id ON cities (province_id);
CREATE INDEX IF NOT EXISTS idx_cities_psgc_code   ON cities (psgc_code);

-- ============================================================
-- BARANGAYS
-- ============================================================
CREATE TABLE IF NOT EXISTS barangays (
  id         uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  city_id    uuid NOT NULL REFERENCES cities(id) ON DELETE CASCADE,
  psgc_code  text UNIQUE NOT NULL,
  name       text NOT NULL,
  postcode   text,
  latitude   numeric(10, 7) NOT NULL DEFAULT 0,
  longitude  numeric(10, 7) NOT NULL DEFAULT 0,
  created_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE barangays ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "psgc_barangays_select" ON barangays;
CREATE POLICY "psgc_barangays_select" ON barangays FOR SELECT
  TO anon, authenticated USING (true);

CREATE INDEX IF NOT EXISTS idx_barangays_city_id    ON barangays (city_id);
CREATE INDEX IF NOT EXISTS idx_barangays_psgc_code  ON barangays (psgc_code);
CREATE INDEX IF NOT EXISTS idx_barangays_postcode   ON barangays (postcode);
CREATE INDEX IF NOT EXISTS idx_barangays_lat_lng    ON barangays (latitude, longitude);
