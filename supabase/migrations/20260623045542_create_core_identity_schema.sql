-- Enable pgcrypto for password hashing and UUID generation
CREATE EXTENSION IF NOT EXISTS pgcrypto;

-- ============================================================
-- USERS TABLE
-- ============================================================
CREATE TABLE users (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  byahe_id text UNIQUE NOT NULL,
  email text UNIQUE NOT NULL,
  password_hash text NOT NULL,
  phone text,
  status text NOT NULL DEFAULT 'active' CHECK (status IN ('active', 'suspended')),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE users ENABLE ROW LEVEL SECURITY;

CREATE POLICY "select_own_user" ON users FOR SELECT
  TO authenticated USING (auth.uid() = id);

CREATE POLICY "update_own_user" ON users FOR UPDATE
  TO authenticated USING (auth.uid() = id) WITH CHECK (auth.uid() = id);

-- ============================================================
-- PROFILES TABLE
-- ============================================================
CREATE TABLE profiles (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  display_name text NOT NULL DEFAULT '',
  avatar_url text,
  kyc_status text NOT NULL DEFAULT 'none' CHECK (kyc_status IN ('none', 'pending', 'verified', 'rejected')),
  kyc_submitted_at timestamptz,
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT profiles_user_id_unique UNIQUE (user_id)
);

ALTER TABLE profiles ENABLE ROW LEVEL SECURITY;

CREATE POLICY "select_own_profile" ON profiles FOR SELECT
  TO authenticated USING (auth.uid() = user_id);

CREATE POLICY "insert_own_profile" ON profiles FOR INSERT
  TO authenticated WITH CHECK (auth.uid() = user_id);

CREATE POLICY "update_own_profile" ON profiles FOR UPDATE
  TO authenticated USING (auth.uid() = user_id) WITH CHECK (auth.uid() = user_id);

CREATE POLICY "delete_own_profile" ON profiles FOR DELETE
  TO authenticated USING (auth.uid() = user_id);

-- ============================================================
-- ROLES TABLE
-- ============================================================
CREATE TABLE roles (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  role_name text UNIQUE NOT NULL,
  description text DEFAULT ''
);

ALTER TABLE roles ENABLE ROW LEVEL SECURITY;

CREATE POLICY "select_roles" ON roles FOR SELECT
  TO authenticated USING (true);

INSERT INTO roles (role_name, description) VALUES
  ('customer', 'End-user who orders, books, and buys'),
  ('merchant', 'Sells goods or food on the platform'),
  ('delivery_rider', 'Delivers food and parcels'),
  ('tnvs_driver', 'Provides ride-hailing transport'),
  ('errand_runner', 'Runs errands for customers'),
  ('car_rental_provider', 'Rents out vehicles'),
  ('event_organizer', 'Creates and manages events'),
  ('tour_operator', 'Operates tours and packages'),
  ('activity_provider', 'Provides activities and experiences'),
  ('lgu_partner', 'Local government unit representative'),
  ('customer_service', 'Internal: handles support tickets'),
  ('admin_executive', 'Internal: approves merchants and handles escalations'),
  ('admin_manager', 'Internal: manages staff and policies'),
  ('super_admin', 'Internal: full platform access');

-- ============================================================
-- USER_ROLES TABLE
-- ============================================================
CREATE TABLE user_roles (
  user_id uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  role_name text NOT NULL REFERENCES roles(role_name) ON DELETE CASCADE,
  assigned_at timestamptz NOT NULL DEFAULT now(),
  assigned_by uuid REFERENCES users(id) ON DELETE SET NULL,
  PRIMARY KEY (user_id, role_name)
);

ALTER TABLE user_roles ENABLE ROW LEVEL SECURITY;

CREATE POLICY "select_own_roles" ON user_roles FOR SELECT
  TO authenticated USING (auth.uid() = user_id);

-- ============================================================
-- ORGANIZATIONS TABLE
-- ============================================================
CREATE TABLE organizations (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  name text NOT NULL,
  type text NOT NULL CHECK (type IN ('lgu', 'business', 'internal')),
  region text,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE organizations ENABLE ROW LEVEL SECURITY;

-- ============================================================
-- ORGANIZATION_MEMBERS TABLE
-- ============================================================
CREATE TABLE organization_members (
  user_id uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  org_id uuid NOT NULL REFERENCES organizations(id) ON DELETE CASCADE,
  role_within_org text NOT NULL DEFAULT 'member',
  joined_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (user_id, org_id)
);

ALTER TABLE organization_members ENABLE ROW LEVEL SECURITY;

CREATE POLICY "select_own_memberships" ON organization_members FOR SELECT
  TO authenticated USING (auth.uid() = user_id);

-- Now add org policy (organization_members exists)
CREATE POLICY "select_own_org" ON organizations FOR SELECT
  TO authenticated USING (
    EXISTS (
      SELECT 1 FROM organization_members
      WHERE organization_members.org_id = organizations.id
        AND organization_members.user_id = auth.uid()
    )
  );

-- Seed internal org
INSERT INTO organizations (name, type, region) VALUES
  ('Byahe365', 'internal', 'National');

-- ============================================================
-- SEQUENCE FOR BYAHE IDs
-- ============================================================
CREATE SEQUENCE byahe_id_seq START WITH 1;

CREATE OR REPLACE FUNCTION generate_byahe_id()
RETURNS text AS $$
BEGIN
  RETURN 'BYAHE-' || LPAD(nextval('byahe_id_seq')::text, 6, '0');
END;
$$ LANGUAGE plpgsql;

-- ============================================================
-- INDEXES
-- ============================================================
CREATE INDEX idx_users_email ON users(email);
CREATE INDEX idx_users_byahe_id ON users(byahe_id);
CREATE INDEX idx_profiles_user_id ON profiles(user_id);
CREATE INDEX idx_user_roles_user_id ON user_roles(user_id);
CREATE INDEX idx_user_roles_role_name ON user_roles(role_name);
CREATE INDEX idx_org_members_user_id ON organization_members(user_id);
CREATE INDEX idx_org_members_org_id ON organization_members(org_id);