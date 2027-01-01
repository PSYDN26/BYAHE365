// The one QA database of BYAHE365 (Cloudflare D1 = SQLite), for the hosted QA
// tracker and every AI tool. Each caller has its own key. A write sends the
// `version` it read: when the row changed since then, the answer is 409 with
// the current row, so an old copy never overwrites a newer result. The
// triggers in migrations/ write the change log.

interface Env {
  DB: D1Database;
  OWNER_KEY_SHA256: string;
}
type Row = Record<string, unknown>;
type Access = 'read' | 'write' | 'admin';

const ROLES = ['C', 'R', 'M', 'A'];
const STATUSES = ['untested', 'pending', 'pass', 'fail', 'blocked', 'skipped'];
const SETTINGS = ['enabled', 'activeRunId', 'catalogRevision'];
const ID = /^[A-Za-z0-9][A-Za-z0-9._-]{0,79}$/;
const MAX_BODY = 2_000_000;

class ApiError extends Error {
  constructor(readonly status: number, readonly code: string, message: string, readonly more: Row = {}) {
    super(message);
  }
}
const bad = (message: string) => new ApiError(400, 'bad_request', message);
const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { 'content-type': 'application/json; charset=utf-8', 'cache-control': 'no-store' },
  });
const now = () => new Date().toISOString();

async function sha256(text: string): Promise<string> {
  const hash = await crypto.subtle.digest('SHA-256', new TextEncoder().encode(text));
  return [...new Uint8Array(hash)].map((b) => b.toString(16).padStart(2, '0')).join('');
}

async function signIn(req: Request, env: Env): Promise<{ name: string; access: Access }> {
  const key = /^Bearer (\S+)$/.exec(req.headers.get('authorization') ?? '')?.[1];
  if (key) {
    const hash = await sha256(key);
    if (env.OWNER_KEY_SHA256 && hash === env.OWNER_KEY_SHA256) return { name: 'owner', access: 'admin' };
    const row = await env.DB.prepare('SELECT name, access FROM api_keys WHERE key_sha256 = ? AND revoked_at IS NULL')
      .bind(hash).first<{ name: string; access: Access }>();
    if (row) return row;
  }
  throw new ApiError(401, 'unauthorized', 'Send a valid key: Authorization: Bearer <key>.');
}

async function body(req: Request): Promise<Row> {
  const text = await req.text();
  if (text.length > MAX_BODY) throw new ApiError(413, 'too_large', 'The body is over 2 MB.');
  try {
    const value = JSON.parse(text);
    if (value && typeof value === 'object' && !Array.isArray(value)) return value as Row;
  } catch { /* falls through */ }
  throw bad('The body must be a JSON object.');
}

function str(value: unknown, name: string, max: number): string {
  if (typeof value !== 'string' || value.length > max) throw bad(`${name} must be text of at most ${max} characters.`);
  return value;
}
function id(value: unknown, name: string): string {
  if (typeof value !== 'string' || !ID.test(value)) throw bad(`${name} must be 1 to 80 letters, numbers, dots, dashes or underscores.`);
  return value;
}
function version(value: unknown): number {
  if (!Number.isInteger(value) || (value as number) < 0) {
    throw bad('Send "version": the version that you read, or 0 for a new record.');
  }
  return value as number;
}
function oneOf(value: unknown, allowed: string[], name: string): string {
  if (!allowed.includes(value as string)) throw bad(`${name} must be one of: ${allowed.join(', ')}.`);
  return value as string;
}

const parse = (row: Row, ...keys: string[]): Row => {
  const out = { ...row };
  for (const k of keys) out[k] = JSON.parse(String(row[k]));
  return out;
};

const all = async (env: Env, sql: string, ...args: unknown[]) =>
  (await env.DB.prepare(sql).bind(...args).all<Row>()).results;

/** Updates one row only when it still has the version that the caller read. */
async function change(
  env: Env, table: string, where: Row, fields: Row, readVersion: number, actor: string,
): Promise<Row> {
  const set = { ...fields, updated_by: actor, updated_at: now() };
  const keys = Object.keys(where);
  const match = keys.map((k) => `${k} = ?`).join(' AND ');
  const row = readVersion === 0
    ? await env.DB.prepare(
        `INSERT INTO ${table} (${[...keys, ...Object.keys(set)].join(', ')})
         VALUES (${[...keys, ...Object.keys(set)].map(() => '?').join(', ')}) ON CONFLICT DO NOTHING RETURNING *`,
      ).bind(...Object.values(where), ...Object.values(set)).first<Row>()
    : await env.DB.prepare(
        `UPDATE ${table} SET ${Object.keys(set).map((k) => `${k} = ?`).join(', ')}, version = version + 1
         WHERE ${match} AND version = ? RETURNING *`,
      ).bind(...Object.values(set), ...Object.values(where), readVersion).first<Row>();
  if (row) return row;
  const current = await env.DB.prepare(`SELECT * FROM ${table} WHERE ${match}`).bind(...Object.values(where)).first<Row>();
  if (!current) throw new ApiError(404, 'not_found', 'This record does not exist.');
  throw new ApiError(409, 'changed', 'Someone changed this record after you read it. Look at "current", then send its version.', { current });
}

async function mustExist(env: Env, table: 'runs' | 'cases', value: string) {
  if (!(await env.DB.prepare(`SELECT 1 FROM ${table} WHERE id = ?`).bind(value).first())) {
    throw new ApiError(404, 'not_found', `${value} is not in ${table}.`);
  }
}

async function state(env: Env) {
  const [settings, runs, cases, results, issues, links] = (await env.DB.batch<Row>([
    'SELECT * FROM settings',
    'SELECT * FROM runs ORDER BY rowid',
    'SELECT * FROM cases ORDER BY rowid',
    'SELECT * FROM results ORDER BY rowid',
    'SELECT * FROM issues ORDER BY rowid',
    'SELECT * FROM case_tickets ORDER BY case_id, ticket_id',
  ].map((sql) => env.DB.prepare(sql)))).map((r) => r.results);
  const tickets = new Map<unknown, unknown[]>();
  for (const l of links) tickets.set(l.case_id, [...(tickets.get(l.case_id) ?? []), l.ticket_id]);
  return {
    settings: Object.fromEntries(settings.map((s) => [s.key, { value: JSON.parse(String(s.value)), version: s.version }])),
    runs: runs.map((r) => parse(r, 'extra')),
    cases: cases.map((c) => ({ ...parse(c, 'extra', 'roles'), tickets: tickets.get(c.id) ?? [] })),
    results: results.map((r) => parse(r, 'extra')),
    issues: issues.map((i) => parse(i, 'extra')),
  };
}

/** The same shape as "Export all records" of the hosted tracker. */
async function exportBackup(env: Env) {
  const s = await state(env);
  const value = (k: string) => s.settings[k]?.value;
  return {
    version: 1,
    catalogRevision: value('catalogRevision') ?? '',
    enabled: value('enabled') ?? { C: true, R: true, M: true, A: true },
    activeRunId: value('activeRunId') ?? '',
    runs: s.runs.map((r: Row) => ({
      id: r.id, name: r.name, build: r.build, platform: r.platform, ...(r.extra as Row),
      results: Object.fromEntries(s.results.filter((x: Row) => x.run_id === r.id).map((x: Row) => [
        `${x.case_id}:${x.role}`,
        { status: x.status, note: x.note, ...(x.tested_at ? { updatedAt: x.tested_at } : {}), ...(x.extra as Row) },
      ])),
    })),
    customTests: s.cases.filter((c: Row) => c.source === 'custom').map((c: Row) => ({
      ...(c.extra as Row),
      // After an edit here the columns are newer than the imported text.
      ...(Number(c.version) > 1 ? { area: c.area, steps: c.steps, expected: c.expected, roles: c.roles } : {}),
    })),
    issues: s.issues.map((i: Row) => ({
      id: i.id, type: i.type, title: i.title, priority: i.priority, status: i.status, area: i.area, detail: i.detail,
      ...(i.test_id ? { testId: i.test_id } : {}), ...(i.extra as Row),
    })),
  };
}

const rest = (row: Row, ...known: string[]) =>
  JSON.stringify(Object.fromEntries(Object.entries(row).filter(([k]) => !known.includes(k))));
const list = (value: unknown, name: string): Row[] => {
  if (!Array.isArray(value) || value.some((v) => !v || typeof v !== 'object')) throw bad(`${name} must be a list of objects.`);
  return value as Row[];
};
const text = (value: unknown) => (value === undefined || value === null ? '' : String(value));

/**
 * Adds the records of a backup. It never changes a record that is there
 * already: one that differs is reported in `conflicts`, for a person to decide.
 */
async function importBackup(env: Env, input: Row, actor: string) {
  const label = str(input.label, 'label', 200);
  const data = input.data as Row;
  if (!data || typeof data !== 'object' || data.version !== 1) throw bad('data must be a tracker backup with version 1.');
  const at = now();
  const before = await exportBackup(env);
  const had = await state(env);
  const caseIds = new Set(had.cases.map((c: Row) => c.id));
  const q = (sql: string, ...args: unknown[]) => env.DB.prepare(sql).bind(...args);
  const todo: D1PreparedStatement[] = [];
  const conflicts: Row[] = [];
  const counts = { runs: 0, results: 0, issues: 0, customTests: 0, unchanged: 0 };
  const canonical = (v: unknown): string => JSON.stringify(v, (_, x) =>
    x && typeof x === 'object' && !Array.isArray(x) ? Object.fromEntries(Object.entries(x).sort(([a], [b]) => (a < b ? -1 : 1))) : x);
  const isNew = (kind: 'runs' | 'results' | 'issues' | 'customTests', key: string, current: unknown, incoming: unknown) => {
    if (current === undefined) { counts[kind]++; return true; }
    if (canonical(current) === canonical(incoming)) counts.unchanged++;
    else conflicts.push({ kind, key, current, incoming });
    return false;
  };

  for (const k of SETTINGS) {
    if (data[k] === undefined || had.settings[k]) continue;
    todo.push(q('INSERT INTO settings (key, value, updated_by, updated_at) VALUES (?, ?, ?, ?)', k, JSON.stringify(data[k]), actor, at));
  }
  const addCase = (caseId: string, source: string, extra: Row = {}) => {
    if (caseIds.has(caseId)) return;
    caseIds.add(caseId);
    todo.push(q('INSERT INTO cases (id, source, steps, expected, extra, updated_by, updated_at) VALUES (?, ?, ?, ?, ?, ?, ?)',
      caseId, source, text(extra.steps ?? extra.title), text(extra.expected), JSON.stringify(extra), actor, at));
  };
  for (const t of list(data.customTests ?? [], 'customTests')) {
    const key = id(t.id, 'custom test id');
    if (isNew('customTests', key, before.customTests.find((x) => (x as Row).id === key), t)) addCase(key, 'custom', t);
  }
  for (const run of list(data.runs, 'runs')) {
    const runId = id(run.id, 'run id');
    const old = before.runs.find((r) => r.id === runId);
    const { results, ...head } = run;
    const { results: oldResults, ...oldHead } = old ?? { results: {} as Row };
    if (isNew('runs', runId, old && oldHead, head)) {
      todo.push(q('INSERT INTO runs (id, name, build, platform, extra, updated_by, updated_at) VALUES (?, ?, ?, ?, ?, ?, ?)',
        runId, text(run.name), text(run.build), text(run.platform), rest(head, 'id', 'name', 'build', 'platform'), actor, at));
    }
    for (const [key, value] of Object.entries((results ?? {}) as Record<string, Row>)) {
      const cut = key.lastIndexOf(':');
      const caseId = id(key.slice(0, cut), 'case id');
      const role = oneOf(key.slice(cut + 1), ROLES, `role of ${key}`);
      addCase(caseId, /^M-\d+$/.test(caseId) ? 'spec' : 'tracker');
      if (!isNew('results', `${runId}/${key}`, (oldResults as Row)[key], value)) continue;
      todo.push(q(`INSERT INTO results (run_id, case_id, role, status, note, tested_at, extra, updated_by, updated_at)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)`, runId, caseId, role, text(value.status), text(value.note),
        value.updatedAt ?? null, rest(value, 'status', 'note', 'updatedAt'), actor, at));
    }
  }
  for (const i of list(data.issues ?? [], 'issues')) {
    const key = id(i.id, 'issue id');
    if (!isNew('issues', key, before.issues.find((x) => x.id === key), i)) continue;
    todo.push(q(`INSERT INTO issues (id, type, title, priority, status, area, detail, test_id, extra, updated_by, updated_at)
      VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`, key, text(i.type), text(i.title), text(i.priority), text(i.status), text(i.area),
      text(i.detail), i.testId ?? null, rest(i, 'id', 'type', 'title', 'priority', 'status', 'area', 'detail', 'testId'), actor, at));
  }
  const raw = JSON.stringify(data);
  todo.push(q('INSERT INTO imports (label, sha256, data, imported_by, imported_at) VALUES (?, ?, ?, ?, ?) ON CONFLICT DO NOTHING',
    label, await sha256(raw), raw, actor, at));
  await env.DB.batch(todo); // all or nothing
  return { added: counts, conflicts };
}

/** Brings in the test cases and tickets of pm/. Results are never touched. */
async function sync(env: Env, input: Row, actor: string) {
  const specVersion = str(input.specVersion, 'specVersion', 40);
  const cases = list(input.cases, 'cases');
  const tickets = list(input.tickets, 'tickets');
  if (!cases.length || !tickets.length) throw bad('cases and tickets must not be empty.');
  const had = await state(env);
  const at = now();
  const q = (sql: string, ...args: unknown[]) => env.DB.prepare(sql).bind(...args);
  const todo: D1PreparedStatement[] = [];
  const done = { casesAdded: 0, casesChanged: 0, casesRetired: 0, ticketsAdded: 0, ticketsChanged: 0 };
  const keptStatus: Row[] = [];

  const oldCases = new Map<unknown, Row>(had.cases.map((c: Row) => [c.id, c]));
  const seen = new Set<string>();
  for (const c of cases) {
    const key = id(c.id, 'case id');
    seen.add(key);
    const old = oldCases.get(key);
    const given = Array.isArray(c.roles) ? c.roles : [];
    // A role that a person added in the tracker, or that has results, stays.
    const roles = JSON.stringify(ROLES.filter((r) => given.includes(r) || (old?.roles as string[] | undefined)?.includes(r)
      || had.results.some((x: Row) => x.case_id === key && x.role === r)));
    const next = [str(c.area, 'area', 200), str(c.steps, 'steps', 5000), str(c.expected, 'expected', 5000), roles];
    if (!old) {
      done.casesAdded++;
      todo.push(q(`INSERT INTO cases (id, source, area, steps, expected, roles, spec_version, updated_by, updated_at)
        VALUES (?, 'spec', ?, ?, ?, ?, ?, ?, ?)`, key, ...next, specVersion, actor, at));
    } else if (old.retired || JSON.stringify([old.area, old.steps, old.expected, JSON.stringify(old.roles)]) !== JSON.stringify(next)) {
      done.casesChanged++;
      todo.push(q(`UPDATE cases SET area = ?, steps = ?, expected = ?, roles = ?, spec_version = ?, retired = 0,
        version = version + 1, updated_by = ?, updated_at = ? WHERE id = ?`, ...next, specVersion, actor, at, key));
    }
  }
  for (const c of had.cases as Row[]) {
    if (c.source !== 'spec' || c.retired || seen.has(String(c.id))) continue;
    done.casesRetired++;
    todo.push(q('UPDATE cases SET retired = 1, version = version + 1, updated_by = ?, updated_at = ? WHERE id = ?', actor, at, c.id));
  }

  const oldIssues = new Map<unknown, Row>(had.issues.map((i: Row) => [i.id, i]));
  for (const t of tickets) {
    const key = id(t.id, 'ticket id');
    const old = oldIssues.get(key);
    const board = str(t.status, 'status', 40);
    // A status that someone set in the tracker stays; the board's own is kept beside it.
    const edited = old && old.board_status !== null && old.status !== old.board_status;
    if (edited && old.status !== board) keptStatus.push({ id: key, tracker: old.status, board });
    const next = [str(t.type, 'type', 40), str(t.title, 'title', 300), str(t.priority, 'priority', 10), edited ? old.status : board,
      str(t.area, 'area', 200), str(t.detail, 'detail', 10000), t.testId ?? old?.test_id ?? null, str(t.phase, 'phase', 40), board];
    if (!old) {
      done.ticketsAdded++;
      todo.push(q(`INSERT INTO issues (id, type, title, priority, status, area, detail, test_id, phase, board_status, updated_by, updated_at)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`, key, ...next, actor, at));
    } else if (JSON.stringify([old.type, old.title, old.priority, old.status, old.area, old.detail, old.test_id, old.phase, old.board_status]) !== JSON.stringify(next)) {
      done.ticketsChanged++;
      todo.push(q(`UPDATE issues SET type = ?, title = ?, priority = ?, status = ?, area = ?, detail = ?, test_id = ?, phase = ?,
        board_status = ?, version = version + 1, updated_by = ?, updated_at = ? WHERE id = ? AND version = ?`, ...next, actor, at, key, old.version));
    }
  }
  const links = JSON.stringify(tickets.flatMap((t) => (Array.isArray(t.cases) ? t.cases : [])
    .filter((c) => seen.has(String(c))).map((c) => [c, t.id])));
  todo.push(q('DELETE FROM case_tickets'));
  todo.push(q(`INSERT OR IGNORE INTO case_tickets (case_id, ticket_id)
    SELECT json_extract(value, '$[0]'), json_extract(value, '$[1]') FROM json_each(?)`, links));
  await env.DB.batch(todo);
  return { ...done, keptStatus };
}

async function route(req: Request, env: Env): Promise<Response> {
  const url = new URL(req.url);
  const path = url.pathname.split('/').filter(Boolean).map((p) => {
    try { return decodeURIComponent(p); } catch { throw bad('The address is not valid.'); }
  });
  if (req.method === 'GET' && url.pathname === '/v1/health') return json({ ok: true });
  const who = await signIn(req, env);
  const needs = (access: Access) => {
    const rank = { read: 0, write: 1, admin: 2 };
    if (rank[who.access] < rank[access]) throw new ApiError(403, 'forbidden', `The key "${who.name}" cannot do this.`);
  };
  // The tracker site may say which person made the change.
  const person = (req.headers.get('x-tracker-person') ?? '').replace(/[^\p{L}\p{N} ._-]/gu, '').trim().slice(0, 60);
  const actor = person ? `${who.name}: ${person}` : who.name;
  const call = `${req.method} ${path.slice(1, 2)[0] ?? ''}${path.length > 2 ? '/+' : ''}`;
  if (path[0] !== 'v1') throw new ApiError(404, 'not_found', 'No such address.');

  switch (call) {
    case 'GET state': return json(await state(env));
    case 'GET export': return json(await exportBackup(env));
    case 'GET changes': {
      const since = Number(url.searchParams.get('since') ?? 0);
      const limit = Number(url.searchParams.get('limit') ?? 200);
      if (!Number.isInteger(since) || since < 0) throw bad('since must be the id of a change.');
      if (!Number.isInteger(limit) || limit < 1 || limit > 1000) throw bad('limit must be 1 to 1000.');
      const rows = await all(env, 'SELECT * FROM changes WHERE id > ? ORDER BY id LIMIT ?', since, limit);
      return json({ changes: rows.map((r) => ({ ...r, before: r.before && JSON.parse(String(r.before)), after: r.after && JSON.parse(String(r.after)) })) });
    }
    case 'PUT results/+': {
      needs('write');
      if (path.length !== 5) throw bad('Use /v1/results/<run>/<case>/<role>.');
      const b = await body(req);
      const where = { run_id: id(path[2], 'run'), case_id: id(path[3], 'case'), role: oneOf(path[4], ROLES, 'role') };
      const fields = { status: oneOf(b.status, STATUSES, 'status'), note: str(b.note ?? '', 'note', 5000), tested_at: now() };
      const v = version(b.version);
      await mustExist(env, 'runs', where.run_id);
      await mustExist(env, 'cases', where.case_id);
      return json(await change(env, 'results', where, fields, v, actor));
    }
    case 'POST runs':
    case 'PATCH runs/+': {
      needs('write');
      const b = await body(req);
      const fields: Row = {};
      for (const k of ['name', 'build', 'platform']) if (b[k] !== undefined) fields[k] = str(b[k], k, 200);
      const isNew = req.method === 'POST';
      if (isNew ? !fields.name : !Object.keys(fields).length) throw bad('Send name, build or platform. A new run needs a name.');
      const v = isNew ? 0 : version(b.version);
      if (!isNew && v === 0) throw bad('version must be the one that you read.');
      return json(await change(env, 'runs', { id: id(isNew ? b.id : path[2], 'run id') }, fields, v, actor), isNew ? 201 : 200);
    }
    case 'POST issues':
    case 'PATCH issues/+': {
      needs('write');
      const b = await body(req);
      const fields: Row = {};
      for (const [k, max] of [['type', 40], ['title', 300], ['priority', 10], ['status', 40], ['area', 200], ['detail', 10000]] as const) {
        if (b[k] !== undefined) fields[k] = str(b[k], k, max);
      }
      if (b.testId !== undefined) fields.test_id = b.testId === null ? null : id(b.testId, 'testId');
      const isNew = req.method === 'POST';
      if (isNew ? !fields.title : !Object.keys(fields).length) throw bad('Nothing to save. A new issue needs a title.');
      const v = isNew ? 0 : version(b.version);
      if (!isNew && v === 0) throw bad('version must be the one that you read.');
      const key = id(isNew ? b.id : path[2], 'issue id');
      if (isNew && /^B365-\d+$/.test(key)) throw bad('B365 numbers come from the project board. Use another id, such as QA-001.');
      return json(await change(env, 'issues', { id: key }, fields, v, actor), isNew ? 201 : 200);
    }
    case 'POST cases':
    case 'PATCH cases/+': {
      needs('write');
      const b = await body(req);
      const fields: Row = {};
      for (const k of ['area', 'steps', 'expected']) if (b[k] !== undefined) fields[k] = str(b[k], k, 5000);
      if (b.roles !== undefined) {
        if (!Array.isArray(b.roles)) throw bad('roles must be a list.');
        fields.roles = JSON.stringify(ROLES.filter((r) => (b.roles as unknown[]).includes(r)));
      }
      const isNew = req.method === 'POST';
      if (isNew ? !fields.steps : !Object.keys(fields).length) throw bad('Nothing to save. A new case needs steps.');
      const key = id(isNew ? b.id : path[2], 'case id');
      if (isNew) {
        if (/^M-\d+$/.test(key)) throw bad('M numbers come from the QA spec. Use another id, such as T-001.');
        fields.source = 'custom';
        fields.extra = JSON.stringify({ id: key, steps: fields.steps, expected: fields.expected ?? '', area: fields.area ?? '', roles: JSON.parse(String(fields.roles ?? '[]')) });
      } else if (/^M-\d+$/.test(key) && Object.keys(fields).some((k) => k !== 'roles')) {
        throw bad('The text of M cases comes from the QA spec. Here you can change only roles.');
      }
      const v = isNew ? 0 : version(b.version);
      if (!isNew && v === 0) throw bad('version must be the one that you read.');
      return json(parse(await change(env, 'cases', { id: key }, fields, v, actor), 'roles', 'extra'), isNew ? 201 : 200);
    }
    case 'PUT settings/+': {
      needs('write');
      const b = await body(req);
      const key = oneOf(path[2], SETTINGS, 'setting');
      if (b.value === undefined) throw bad('Send value.');
      if (key === 'activeRunId') await mustExist(env, 'runs', id(b.value, 'value'));
      const value = JSON.stringify(b.value);
      if (value.length > 2000) throw bad('value is too long.');
      return json(parse(await change(env, 'settings', { key }, { value }, version(b.version), actor), 'value'));
    }
    case 'POST sync': needs('write'); return json(await sync(env, await body(req), actor));
    case 'POST import': needs('admin'); return json(await importBackup(env, await body(req), actor));
    case 'GET keys':
      needs('admin');
      return json({ keys: await all(env, 'SELECT name, access, created_at, revoked_at FROM api_keys ORDER BY name') });
    case 'PUT keys/+': {
      // The caller makes the key and sends only its SHA-256. This also replaces an old key.
      needs('admin');
      const b = await body(req);
      const name = id(path[2], 'key name');
      if (name === 'owner') throw bad('owner is set in wrangler.jsonc.');
      if (typeof b.sha256 !== 'string' || !/^[0-9a-f]{64}$/.test(b.sha256)) throw bad('sha256 must be 64 hex characters.');
      const access = oneOf(b.access, ['read', 'write', 'admin'], 'access');
      await env.DB.prepare(`INSERT INTO api_keys (name, key_sha256, access, created_at) VALUES (?1, ?2, ?3, ?4)
        ON CONFLICT (name) DO UPDATE SET key_sha256 = ?2, access = ?3, created_at = ?4, revoked_at = NULL`)
        .bind(name, b.sha256, access, now()).run();
      return json({ name, access });
    }
    case 'DELETE keys/+': {
      needs('admin');
      const r = await env.DB.prepare('UPDATE api_keys SET revoked_at = ? WHERE name = ? AND revoked_at IS NULL').bind(now(), path[2]).run();
      if (!r.meta.changes) throw new ApiError(404, 'not_found', 'No such key.');
      return json({ revoked: path[2] });
    }
  }
  throw new ApiError(404, 'not_found', 'No such address. See infra/qa-tracker/README.md.');
}

export default {
  async fetch(req, env): Promise<Response> {
    try {
      return await route(req, env);
    } catch (e) {
      if (e instanceof ApiError) return json({ error: e.code, message: e.message, ...e.more }, e.status);
      console.error(e);
      return json({ error: 'server_error', message: 'The change was not saved. Try again.' }, 500);
    }
  },
} satisfies ExportedHandler<Env>;
