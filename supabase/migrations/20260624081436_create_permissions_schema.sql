-- ============================================================
-- PERMISSIONS TABLE
-- ============================================================
CREATE TABLE permissions (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  name text UNIQUE NOT NULL,
  description text NOT NULL DEFAULT '',
  created_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE permissions ENABLE ROW LEVEL SECURITY;

CREATE POLICY "select_permissions" ON permissions FOR SELECT
  TO authenticated USING (true);

-- ============================================================
-- ROLE_PERMISSIONS TABLE
-- ============================================================
CREATE TABLE role_permissions (
  role_name text NOT NULL REFERENCES roles(role_name) ON DELETE CASCADE,
  permission_name text NOT NULL REFERENCES permissions(name) ON DELETE CASCADE,
  granted_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (role_name, permission_name)
);

ALTER TABLE role_permissions ENABLE ROW LEVEL SECURITY;

CREATE POLICY "select_role_permissions" ON role_permissions FOR SELECT
  TO authenticated USING (true);

-- ============================================================
-- SEED: Permissions
-- ============================================================
INSERT INTO permissions (name, description) VALUES
  ('view_users',          'View user list, profiles, and KYC status'),
  ('manage_users',        'Suspend or activate users and assign roles'),
  ('view_kyc',            'View KYC submissions and ID documents'),
  ('approve_kyc',         'Approve or reject KYC submissions'),
  ('view_applications',   'View partner role applications'),
  ('approve_applications','Approve or reject partner applications'),
  ('view_organizations',  'View organizations and their members'),
  ('manage_organizations','Create, edit, delete organizations and manage members'),
  ('view_reports',        'View dashboard statistics and reports'),
  ('view_audit_log',      'View the admin action audit log'),
  ('manage_permissions',  'Edit which roles have which permissions');

-- ============================================================
-- SEED: Role → Permission mappings
-- ============================================================

-- customer_service: read-only access to key queues
INSERT INTO role_permissions (role_name, permission_name) VALUES
  ('customer_service', 'view_users'),
  ('customer_service', 'view_kyc'),
  ('customer_service', 'view_applications');

-- admin_executive: can view and approve, but not manage orgs/permissions
INSERT INTO role_permissions (role_name, permission_name) VALUES
  ('admin_executive', 'view_users'),
  ('admin_executive', 'manage_users'),
  ('admin_executive', 'view_kyc'),
  ('admin_executive', 'approve_kyc'),
  ('admin_executive', 'view_applications'),
  ('admin_executive', 'approve_applications'),
  ('admin_executive', 'view_organizations'),
  ('admin_executive', 'view_reports'),
  ('admin_executive', 'view_audit_log');

-- admin_manager: all of executive + org management
INSERT INTO role_permissions (role_name, permission_name) VALUES
  ('admin_manager', 'view_users'),
  ('admin_manager', 'manage_users'),
  ('admin_manager', 'view_kyc'),
  ('admin_manager', 'approve_kyc'),
  ('admin_manager', 'view_applications'),
  ('admin_manager', 'approve_applications'),
  ('admin_manager', 'view_organizations'),
  ('admin_manager', 'manage_organizations'),
  ('admin_manager', 'view_reports'),
  ('admin_manager', 'view_audit_log');

-- super_admin: all permissions (also bypassed in code, this seeds the UI display)
INSERT INTO role_permissions (role_name, permission_name)
  SELECT 'super_admin', name FROM permissions;

-- ============================================================
-- INDEXES
-- ============================================================
CREATE INDEX idx_role_permissions_role ON role_permissions(role_name);
CREATE INDEX idx_role_permissions_permission ON role_permissions(permission_name);
