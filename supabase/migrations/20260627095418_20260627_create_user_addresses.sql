/*
# Create user_addresses table

## Summary
Adds a saved addresses system so customers can store named delivery addresses
and quickly reuse them without re-entering PSGC details every time they order.

## New Tables

### user_addresses
Stores customer-saved delivery addresses. Each row belongs to one user.

Columns:
- id (uuid, PK) — row identifier
- user_id (uuid, FK → users.id) — owner; references the app's custom users table
- label (text) — friendly name like "Home", "Office", "Mom's House"
- street (text) — house/unit number and street name
- region_psgc (text) — 2-digit PSGC region code
- province_psgc (text) — 4-digit PSGC province code
- city_psgc (text) — 6-digit PSGC city/municipality code
- barangay_psgc (text) — 9-digit PSGC barangay code
- latitude (numeric, nullable) — GPS latitude; auto-filled from barangay centroid
- longitude (numeric, nullable) — GPS longitude; auto-filled from barangay centroid
- notes (text, nullable) — delivery notes, e.g. "Blue gate, 2nd floor"
- is_default (boolean) — if true, this address is pre-selected in the cart
- created_at / updated_at (timestamptz)

## Security

RLS enabled. Policies use the app's custom users table (NOT auth.users), so
ownership is checked via a sub-select matching the Supabase auth UID to the
custom users.id column. Service-role edge functions bypass RLS entirely.

Four separate policies (select, insert, update, delete) scoped to authenticated
users who own the row.

## Notes

1. The edge function user-addresses uses the service role key and bypasses RLS,
   so these policies are the safety net for direct Supabase client access.
2. No UNIQUE constraint on label — users can have two addresses with the same label.
3. is_default is advisory; the application enforces only one default per user in
   the edge function logic (unsets other defaults when one is set).
*/

CREATE TABLE IF NOT EXISTS user_addresses (
  id            uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id       uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  label         text NOT NULL,
  street        text NOT NULL,
  region_psgc   text NOT NULL,
  province_psgc text NOT NULL,
  city_psgc     text NOT NULL,
  barangay_psgc text NOT NULL,
  latitude      numeric,
  longitude     numeric,
  notes         text,
  is_default    boolean NOT NULL DEFAULT false,
  created_at    timestamptz NOT NULL DEFAULT now(),
  updated_at    timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_user_addresses_user_id ON user_addresses(user_id);
CREATE INDEX IF NOT EXISTS idx_user_addresses_default  ON user_addresses(user_id, is_default);

ALTER TABLE user_addresses ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "select_own_addresses" ON user_addresses;
CREATE POLICY "select_own_addresses" ON user_addresses FOR SELECT
  TO authenticated
  USING (user_id = (SELECT id FROM users WHERE id = user_addresses.user_id AND id IN (SELECT id FROM users WHERE id::text = auth.uid()::text)));

DROP POLICY IF EXISTS "insert_own_addresses" ON user_addresses;
CREATE POLICY "insert_own_addresses" ON user_addresses FOR INSERT
  TO authenticated
  WITH CHECK (user_id = (SELECT id FROM users WHERE id::text = auth.uid()::text));

DROP POLICY IF EXISTS "update_own_addresses" ON user_addresses;
CREATE POLICY "update_own_addresses" ON user_addresses FOR UPDATE
  TO authenticated
  USING (user_id = (SELECT id FROM users WHERE id::text = auth.uid()::text))
  WITH CHECK (user_id = (SELECT id FROM users WHERE id::text = auth.uid()::text));

DROP POLICY IF EXISTS "delete_own_addresses" ON user_addresses;
CREATE POLICY "delete_own_addresses" ON user_addresses FOR DELETE
  TO authenticated
  USING (user_id = (SELECT id FROM users WHERE id::text = auth.uid()::text));
