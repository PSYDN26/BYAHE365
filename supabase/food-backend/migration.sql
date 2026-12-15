-- ============================================================
-- Byahe365 Food Backend — Database Migration
-- Apply this to the Food Supabase project (ztzqepzshdulmmeoknng)
-- ============================================================

-- Gateway user mirror
CREATE TABLE IF NOT EXISTS users (
  id           uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  external_id  text UNIQUE NOT NULL,
  display_name text,
  email        text,
  created_at   timestamptz DEFAULT now()
);

-- Restaurants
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
    CHECK (status IN ('active', 'inactive', 'suspended')),
  created_at       timestamptz DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_restaurants_owner        ON restaurants (owner_byahe_id);
CREATE INDEX IF NOT EXISTS idx_restaurants_status       ON restaurants (status);
CREATE INDEX IF NOT EXISTS idx_restaurants_city_psgc    ON restaurants (city_psgc);
CREATE INDEX IF NOT EXISTS idx_restaurants_barangay_psgc ON restaurants (barangay_psgc);
CREATE INDEX IF NOT EXISTS idx_restaurants_lat_lng      ON restaurants (latitude, longitude);

-- Menu categories
CREATE TABLE IF NOT EXISTS menu_categories (
  id            uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  restaurant_id uuid NOT NULL REFERENCES restaurants(id) ON DELETE CASCADE,
  name          text NOT NULL,
  sort_order    int NOT NULL DEFAULT 0
);
CREATE INDEX IF NOT EXISTS idx_menu_categories_restaurant ON menu_categories (restaurant_id);

-- Menu items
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

-- Orders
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
  created_at           timestamptz DEFAULT now(),
  accepted_at          timestamptz,
  ready_at             timestamptz,
  assigned_at          timestamptz,
  on_the_way_at        timestamptz,
  delivered_at         timestamptz
);
CREATE INDEX IF NOT EXISTS idx_orders_customer    ON orders (customer_byahe_id);
CREATE INDEX IF NOT EXISTS idx_orders_restaurant  ON orders (restaurant_id, status);
CREATE INDEX IF NOT EXISTS idx_orders_created_at  ON orders (created_at DESC);
CREATE INDEX IF NOT EXISTS idx_orders_delivery_barangay ON orders ((delivery_address->>'barangay_psgc'));
CREATE INDEX IF NOT EXISTS idx_orders_delivery_city     ON orders ((delivery_address->>'city_psgc'));

-- Order items (normalized, for analytics)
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

-- Enable RLS on all tables
ALTER TABLE users            ENABLE ROW LEVEL SECURITY;
ALTER TABLE restaurants      ENABLE ROW LEVEL SECURITY;
ALTER TABLE menu_categories  ENABLE ROW LEVEL SECURITY;
ALTER TABLE menu_items       ENABLE ROW LEVEL SECURITY;
ALTER TABLE orders           ENABLE ROW LEVEL SECURITY;
ALTER TABLE order_items      ENABLE ROW LEVEL SECURITY;

-- Service role bypass policies (all edge functions use service_role key)
CREATE POLICY "service_users"           ON users           FOR ALL TO service_role USING (true) WITH CHECK (true);
CREATE POLICY "service_restaurants"     ON restaurants     FOR ALL TO service_role USING (true) WITH CHECK (true);
CREATE POLICY "service_menu_categories" ON menu_categories FOR ALL TO service_role USING (true) WITH CHECK (true);
CREATE POLICY "service_menu_items"      ON menu_items      FOR ALL TO service_role USING (true) WITH CHECK (true);
CREATE POLICY "service_orders"          ON orders          FOR ALL TO service_role USING (true) WITH CHECK (true);
CREATE POLICY "service_order_items"     ON order_items     FOR ALL TO service_role USING (true) WITH CHECK (true);
