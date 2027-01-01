-- QA tracker. All times are ISO 8601 UTC text. `version` goes up by one at each
-- change; a writer must send the version it read (see src/index.ts).

CREATE TABLE api_keys (
  name TEXT PRIMARY KEY,                -- claude-code, codex, chatgpt-site, antigravity...
  key_sha256 TEXT NOT NULL UNIQUE,      -- the key itself is never stored
  access TEXT NOT NULL CHECK (access IN ('read', 'write', 'admin')),
  created_at TEXT NOT NULL,
  revoked_at TEXT
);

CREATE TABLE settings (
  key TEXT PRIMARY KEY,
  value TEXT NOT NULL,                  -- JSON
  version INTEGER NOT NULL DEFAULT 1,
  updated_by TEXT NOT NULL,
  updated_at TEXT NOT NULL
);

CREATE TABLE cases (
  id TEXT PRIMARY KEY,                  -- M-14, or the old tracker's own id
  source TEXT NOT NULL CHECK (source IN ('spec', 'tracker', 'custom')),
  area TEXT NOT NULL DEFAULT '',
  steps TEXT NOT NULL DEFAULT '',
  expected TEXT NOT NULL DEFAULT '',
  roles TEXT NOT NULL DEFAULT '[]',     -- JSON list of C, R, M, A
  spec_version TEXT,                    -- QA spec version of the last change
  retired INTEGER NOT NULL DEFAULT 0,
  extra TEXT NOT NULL DEFAULT '{}',     -- fields of an old custom test, as they came
  version INTEGER NOT NULL DEFAULT 1,
  updated_by TEXT NOT NULL,
  updated_at TEXT NOT NULL
);

CREATE TABLE runs (
  id TEXT PRIMARY KEY,
  name TEXT NOT NULL,
  build TEXT NOT NULL DEFAULT '',
  platform TEXT NOT NULL DEFAULT '',
  extra TEXT NOT NULL DEFAULT '{}',
  version INTEGER NOT NULL DEFAULT 1,
  updated_by TEXT NOT NULL,
  updated_at TEXT NOT NULL
);

CREATE TABLE results (
  run_id TEXT NOT NULL REFERENCES runs(id),
  case_id TEXT NOT NULL REFERENCES cases(id),
  role TEXT NOT NULL,                   -- C customer, R rider, M merchant, A admin
  status TEXT NOT NULL,
  note TEXT NOT NULL DEFAULT '',
  tested_at TEXT,                       -- null when the old tracker had no time
  extra TEXT NOT NULL DEFAULT '{}',
  version INTEGER NOT NULL DEFAULT 1,
  updated_by TEXT NOT NULL,
  updated_at TEXT NOT NULL,
  PRIMARY KEY (run_id, case_id, role)
);
CREATE INDEX results_by_status ON results (status, run_id);

CREATE TABLE issues (
  id TEXT PRIMARY KEY,                  -- B365-015 for a ticket of pm/, else the tracker's id
  type TEXT NOT NULL DEFAULT '',
  title TEXT NOT NULL,
  priority TEXT NOT NULL DEFAULT '',
  status TEXT NOT NULL DEFAULT 'Open',
  area TEXT NOT NULL DEFAULT '',
  detail TEXT NOT NULL DEFAULT '',
  test_id TEXT,
  phase TEXT,                           -- phase on the project board; only the sync writes it
  board_status TEXT,                    -- status that the board gives; differs from status after an edit here
  extra TEXT NOT NULL DEFAULT '{}',
  version INTEGER NOT NULL DEFAULT 1,
  updated_by TEXT NOT NULL,
  updated_at TEXT NOT NULL
);

CREATE TABLE case_tickets (
  case_id TEXT NOT NULL REFERENCES cases(id),
  ticket_id TEXT NOT NULL REFERENCES issues(id),
  PRIMARY KEY (case_id, ticket_id)
);

-- Each imported file, unchanged, as a backup.
CREATE TABLE imports (
  id INTEGER PRIMARY KEY,
  label TEXT NOT NULL,
  sha256 TEXT NOT NULL UNIQUE,
  data TEXT NOT NULL,
  imported_by TEXT NOT NULL,
  imported_at TEXT NOT NULL
);

-- Who changed what. Only the triggers below write it, so no path can skip it.
CREATE TABLE changes (
  id INTEGER PRIMARY KEY,
  at TEXT NOT NULL,
  actor TEXT NOT NULL,
  entity TEXT NOT NULL,
  entity_id TEXT NOT NULL,
  before TEXT,
  after TEXT
);

CREATE TRIGGER results_log_insert AFTER INSERT ON results BEGIN
  INSERT INTO changes (at, actor, entity, entity_id, before, after)
  VALUES (NEW.updated_at, NEW.updated_by, 'results', NEW.run_id || '/' || NEW.case_id || ':' || NEW.role,
    NULL,
    json_object('status', NEW.status, 'note', NEW.note, 'tested_at', NEW.tested_at, 'version', NEW.version));
END;

CREATE TRIGGER results_log_update AFTER UPDATE ON results BEGIN
  INSERT INTO changes (at, actor, entity, entity_id, before, after)
  VALUES (NEW.updated_at, NEW.updated_by, 'results', NEW.run_id || '/' || NEW.case_id || ':' || NEW.role,
    json_object('status', OLD.status, 'note', OLD.note, 'tested_at', OLD.tested_at, 'version', OLD.version),
    json_object('status', NEW.status, 'note', NEW.note, 'tested_at', NEW.tested_at, 'version', NEW.version));
END;

CREATE TRIGGER results_no_delete BEFORE DELETE ON results BEGIN
  SELECT RAISE(ABORT, 'QA records are never deleted');
END;

CREATE TRIGGER runs_log_insert AFTER INSERT ON runs BEGIN
  INSERT INTO changes (at, actor, entity, entity_id, before, after)
  VALUES (NEW.updated_at, NEW.updated_by, 'runs', NEW.id,
    NULL,
    json_object('name', NEW.name, 'build', NEW.build, 'platform', NEW.platform, 'version', NEW.version));
END;

CREATE TRIGGER runs_log_update AFTER UPDATE ON runs BEGIN
  INSERT INTO changes (at, actor, entity, entity_id, before, after)
  VALUES (NEW.updated_at, NEW.updated_by, 'runs', NEW.id,
    json_object('name', OLD.name, 'build', OLD.build, 'platform', OLD.platform, 'version', OLD.version),
    json_object('name', NEW.name, 'build', NEW.build, 'platform', NEW.platform, 'version', NEW.version));
END;

CREATE TRIGGER runs_no_delete BEFORE DELETE ON runs BEGIN
  SELECT RAISE(ABORT, 'QA records are never deleted');
END;

CREATE TRIGGER issues_log_insert AFTER INSERT ON issues BEGIN
  INSERT INTO changes (at, actor, entity, entity_id, before, after)
  VALUES (NEW.updated_at, NEW.updated_by, 'issues', NEW.id,
    NULL,
    json_object('type', NEW.type, 'title', NEW.title, 'priority', NEW.priority, 'status', NEW.status, 'area', NEW.area, 'detail', NEW.detail, 'test_id', NEW.test_id, 'phase', NEW.phase, 'version', NEW.version));
END;

CREATE TRIGGER issues_log_update AFTER UPDATE ON issues BEGIN
  INSERT INTO changes (at, actor, entity, entity_id, before, after)
  VALUES (NEW.updated_at, NEW.updated_by, 'issues', NEW.id,
    json_object('type', OLD.type, 'title', OLD.title, 'priority', OLD.priority, 'status', OLD.status, 'area', OLD.area, 'detail', OLD.detail, 'test_id', OLD.test_id, 'phase', OLD.phase, 'version', OLD.version),
    json_object('type', NEW.type, 'title', NEW.title, 'priority', NEW.priority, 'status', NEW.status, 'area', NEW.area, 'detail', NEW.detail, 'test_id', NEW.test_id, 'phase', NEW.phase, 'version', NEW.version));
END;

CREATE TRIGGER issues_no_delete BEFORE DELETE ON issues BEGIN
  SELECT RAISE(ABORT, 'QA records are never deleted');
END;

CREATE TRIGGER cases_log_insert AFTER INSERT ON cases BEGIN
  INSERT INTO changes (at, actor, entity, entity_id, before, after)
  VALUES (NEW.updated_at, NEW.updated_by, 'cases', NEW.id,
    NULL,
    json_object('area', NEW.area, 'steps', NEW.steps, 'expected', NEW.expected, 'roles', NEW.roles, 'retired', NEW.retired, 'version', NEW.version));
END;

CREATE TRIGGER cases_log_update AFTER UPDATE ON cases BEGIN
  INSERT INTO changes (at, actor, entity, entity_id, before, after)
  VALUES (NEW.updated_at, NEW.updated_by, 'cases', NEW.id,
    json_object('area', OLD.area, 'steps', OLD.steps, 'expected', OLD.expected, 'roles', OLD.roles, 'retired', OLD.retired, 'version', OLD.version),
    json_object('area', NEW.area, 'steps', NEW.steps, 'expected', NEW.expected, 'roles', NEW.roles, 'retired', NEW.retired, 'version', NEW.version));
END;

CREATE TRIGGER cases_no_delete BEFORE DELETE ON cases BEGIN
  SELECT RAISE(ABORT, 'QA records are never deleted');
END;

CREATE TRIGGER settings_log_insert AFTER INSERT ON settings BEGIN
  INSERT INTO changes (at, actor, entity, entity_id, before, after)
  VALUES (NEW.updated_at, NEW.updated_by, 'settings', NEW.key,
    NULL,
    json_object('value', NEW.value, 'version', NEW.version));
END;

CREATE TRIGGER settings_log_update AFTER UPDATE ON settings BEGIN
  INSERT INTO changes (at, actor, entity, entity_id, before, after)
  VALUES (NEW.updated_at, NEW.updated_by, 'settings', NEW.key,
    json_object('value', OLD.value, 'version', OLD.version),
    json_object('value', NEW.value, 'version', NEW.version));
END;

CREATE TRIGGER settings_no_delete BEFORE DELETE ON settings BEGIN
  SELECT RAISE(ABORT, 'QA records are never deleted');
END;

