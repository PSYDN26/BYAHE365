CREATE TABLE audit_log (
  id             uuid        PRIMARY KEY DEFAULT gen_random_uuid(),
  actor_id       uuid        REFERENCES users(id) ON DELETE SET NULL,
  actor_byahe_id text,
  actor_name     text,
  action         text        NOT NULL,
  target_user_id uuid        REFERENCES users(id) ON DELETE SET NULL,
  target_byahe_id text,
  target_name    text,
  details        jsonb,
  created_at     timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX audit_log_created_at_idx     ON audit_log(created_at DESC);
CREATE INDEX audit_log_actor_id_idx       ON audit_log(actor_id);
CREATE INDEX audit_log_target_user_id_idx ON audit_log(target_user_id);
CREATE INDEX audit_log_action_idx         ON audit_log(action);

ALTER TABLE audit_log ENABLE ROW LEVEL SECURITY;

-- Only accessible via service_role (edge functions); no direct user policies needed.
-- Explicitly deny all authenticated access so the table is never exposed directly.
CREATE POLICY "audit_log_deny_direct_access" ON audit_log
  FOR ALL TO authenticated USING (false);
