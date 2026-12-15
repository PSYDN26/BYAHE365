
-- ============================================================
-- PARTNER APPLICATIONS TABLE
-- ============================================================
CREATE TABLE partner_applications (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  role_name text NOT NULL REFERENCES roles(role_name) ON DELETE CASCADE,
  status text NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'approved', 'rejected')),
  form_data jsonb NOT NULL DEFAULT '{}',
  submitted_at timestamptz NOT NULL DEFAULT now(),
  reviewed_at timestamptz,
  reviewed_by uuid REFERENCES users(id) ON DELETE SET NULL,
  reviewer_note text,
  CONSTRAINT one_pending_per_user UNIQUE NULLS NOT DISTINCT (user_id, status) DEFERRABLE INITIALLY DEFERRED
);

-- Drop the partial-unique workaround and use a proper partial unique index instead
ALTER TABLE partner_applications DROP CONSTRAINT one_pending_per_user;

-- Only one pending application per user at any given time
CREATE UNIQUE INDEX partner_applications_one_pending_per_user
  ON partner_applications (user_id)
  WHERE status = 'pending';

ALTER TABLE partner_applications ENABLE ROW LEVEL SECURITY;

CREATE POLICY "select_own_applications" ON partner_applications FOR SELECT
  TO authenticated USING (auth.uid() = user_id);

CREATE POLICY "insert_own_applications" ON partner_applications FOR INSERT
  TO authenticated WITH CHECK (auth.uid() = user_id);

-- Only service role (edge functions) can update (approve/reject)
CREATE POLICY "update_applications_service" ON partner_applications FOR UPDATE
  TO service_role USING (true) WITH CHECK (true);

CREATE POLICY "select_applications_service" ON partner_applications FOR SELECT
  TO service_role USING (true);

-- ============================================================
-- INDEXES
-- ============================================================
CREATE INDEX idx_partner_apps_user_id ON partner_applications(user_id);
CREATE INDEX idx_partner_apps_status ON partner_applications(status);
CREATE INDEX idx_partner_apps_role ON partner_applications(role_name);
