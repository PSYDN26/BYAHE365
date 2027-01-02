// Runs the real Worker on a local D1 (wrangler dev). `npm test`.
import assert from 'node:assert/strict';
import { execFileSync, spawn } from 'node:child_process';
import { createHash } from 'node:crypto';
import { mkdtempSync, readFileSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { after, before, test } from 'node:test';
import { fileURLToPath } from 'node:url';
import { boardStatus, casesIn, readBoard } from '../../../pm/qa.mjs';

const dir = fileURLToPath(new URL('..', import.meta.url));
const pmDir = fileURLToPath(new URL('../../../pm', import.meta.url));
const store = mkdtempSync(join(tmpdir(), 'qa-d1-'));
const base = 'http://127.0.0.1:8799/v1/';
const OWNER = 'test-owner-key';
const hash = (t) => createHash('sha256').update(t).digest('hex');
const wrangler = join(dir, 'node_modules/wrangler/bin/wrangler.js');
let server;

const call = async (method, path, body, key = OWNER, headers = {}) => {
  const r = await fetch(base + path, { method, headers: { authorization: `Bearer ${key}`, ...headers }, body: body && JSON.stringify(body) });
  return { status: r.status, body: await r.json() };
};
const ok = async (...args) => {
  const r = await call(...args);
  assert.ok(r.status < 300, JSON.stringify(r));
  return r.body;
};

// Made-up records in the tracker's own format. TRACKER_BACKUP=<file> tests a real one.
const sample = {
  version: 1, catalogRevision: 'abc', enabled: { C: true, R: true, M: true, A: false }, activeRunId: 'run-2',
  runs: [
    { id: 'run-1', name: 'First', build: '1', platform: 'Android', results: { 'send-docs:R': { status: 'pass', note: 'ok' } } },
    { id: 'run-2', name: 'Second', build: '2', platform: 'All', results: {
      'M-10:C': { status: 'pass', note: '', updatedAt: '2026-12-28T07:02:32.296Z' },
      'M-14:R': { status: 'pending', note: 'Line 1\nLine 2 ₱ "quoted"', updatedAt: '2026-12-28T07:02:33.296Z' } } },
  ],
  customTests: [{ id: 'custom-1', title: 'Own test', odd: [1] }],
  issues: [
    { id: 'B365-001', type: 'Task', title: 'Board', priority: 'P1', status: 'Done', area: 'F-01', detail: 'x' },
    { id: 'B365-015', type: 'Bug', title: 'Upload', priority: 'P1', status: 'Ready for retest', area: 'F-03', detail: 'y', testId: 'M-14' },
  ],
};
const backup = process.env.TRACKER_BACKUP ? JSON.parse(readFileSync(process.env.TRACKER_BACKUP, 'utf8')) : sample;

before(async () => {
  const env = { ...process.env, CI: '1', WRANGLER_SEND_METRICS: 'false' };
  execFileSync(process.execPath, [wrangler, 'd1', 'migrations', 'apply', 'DB', '--local', '--persist-to', store], { cwd: dir, env, stdio: 'pipe' });
  server = spawn(process.execPath, [wrangler, 'dev', '--local', '--port', '8799', '--persist-to', store, '--var', `OWNER_KEY_SHA256:${hash(OWNER)}`], { cwd: dir, env, stdio: 'pipe' });
  let log = '';
  for (const s of [server.stdout, server.stderr]) s.on('data', (d) => { log += d; });
  for (let i = 0; i < 120; i++) {
    if (await fetch(`${base}health`).then((r) => r.ok, () => false)) return;
    await new Promise((r) => setTimeout(r, 500));
  }
  throw new Error(`wrangler dev did not start:\n${log}`);
});
after(async () => {
  const ended = new Promise((r) => { server.once('exit', r); });
  server.kill('SIGTERM');
  await ended;
  rmSync(store, { recursive: true, force: true });
});

test('a backup comes back the same, and a second import adds nothing', async () => {
  const first = await ok('POST', 'import', { label: 'test', data: backup });
  assert.equal(first.added.runs, backup.runs.length);
  assert.equal(first.added.results, backup.runs.reduce((n, r) => n + Object.keys(r.results).length, 0));
  assert.equal(first.added.issues, backup.issues.length);
  assert.deepEqual(first.conflicts, []);
  assert.deepEqual(await ok('GET', 'export'), backup);

  const again = await ok('POST', 'import', { label: 'test', data: backup });
  assert.deepEqual({ ...again.added, unchanged: 0 }, { runs: 0, results: 0, issues: 0, customTests: 0, unchanged: 0 });
  assert.deepEqual(again.conflicts, []);
});

test('a different backup never overwrites: the difference is reported', async () => {
  const other = structuredClone(backup);
  const run = other.runs.at(-1);
  run.results['M-10:C'] = { status: 'fail', note: 'other tester' };
  run.results['M-11:A'] = { status: 'pass', note: 'only here' };
  const r = await ok('POST', 'import', { label: 'other', data: other });
  assert.equal(r.added.results, 1);
  assert.deepEqual(r.conflicts.map((c) => c.key), [`${run.id}/M-10:C`]);
  const saved = (await ok('GET', 'export')).runs.at(-1).results;
  assert.deepEqual(saved['M-10:C'], backup.runs.at(-1).results['M-10:C']);
});

test('an old copy cannot overwrite a newer result, and the log names who changed it', async () => {
  const path = `results/${backup.runs.at(-1).id}/M-14/C`;
  await ok('PUT', 'keys/codex', { access: 'write', sha256: hash('codex-key') });
  const had = (await ok('GET', 'state')).results.find((r) => path === `results/${r.run_id}/${r.case_id}/${r.role}`);
  const v = had?.version ?? 0;
  assert.equal((await ok('PUT', path, { status: 'fail', note: 'a', version: v }, 'codex-key', { 'x-tracker-person': 'Ana <b>' })).version, v + 1);
  const late = await call('PUT', path, { status: 'pass', note: 'b', version: v });
  assert.equal(late.status, 409);
  assert.equal(late.body.current.note, 'a');
  // Two writers at the same moment: exactly one wins.
  const both = await Promise.all(['x', 'y'].map((note) => call('PUT', path, { status: 'pass', note, version: v + 1 })));
  assert.deepEqual(both.map((r) => r.status).sort(), [200, 409]);

  const { changes } = await ok('GET', 'changes?limit=1000');
  const mine = changes.filter((c) => c.entity_id.endsWith('/M-14:C') && c.after.version > v);
  assert.deepEqual(mine.map((c) => c.actor), ['codex: Ana b', 'owner']);
  assert.equal(mine[1].before.status, 'fail');
});

test('keys: none, wrong, read only and stopped keys are refused', async () => {
  assert.equal((await fetch(`${base}state`)).status, 401);
  assert.equal((await call('GET', 'state', undefined, 'wrong')).status, 401);
  await ok('PUT', 'keys/viewer', { access: 'read', sha256: hash('viewer-key') });
  await ok('GET', 'state', undefined, 'viewer-key');
  assert.equal((await call('POST', 'runs', { id: 'n', name: 'n' }, 'viewer-key')).status, 403);
  assert.equal((await call('GET', 'keys', undefined, 'codex-key')).status, 403);
  assert.equal((await call('POST', 'import', { label: 'x', data: backup }, 'codex-key')).status, 403);
  await ok('DELETE', 'keys/viewer');
  assert.equal((await call('GET', 'state', undefined, 'viewer-key')).status, 401);
});

test('bad input is refused and saves nothing', async () => {
  const run = backup.runs.at(-1).id;
  for (const [method, path, body, status] of [
    ['PUT', `results/${run}/M-10/C`, { status: 'passed', version: 1 }, 400],
    ['PUT', `results/${run}/M-10/C`, { status: 'pass' }, 400],
    ['PUT', `results/${run}/M-10/X`, { status: 'pass', version: 0 }, 400],
    ['PUT', `results/nope/M-10/C`, { status: 'pass', version: 0 }, 404],
    ['PUT', `results/${run}/M-9999/C`, { status: 'pass', version: 0 }, 404],
    ['PATCH', 'issues/QA-404', { status: 'Done', version: 1 }, 404],
    ['POST', 'issues', { id: 'B365-999', title: 'x' }, 400],
    ['PUT', 'settings/activeRunId', { value: 'nope', version: 1 }, 404],
    ['GET', 'nothing', undefined, 404],
    ['GET', '%E0%A4%A', undefined, 400],
  ]) assert.equal((await call(method, path, body)).status, status, `${method} ${path}`);
});

test('sync brings the real board and spec, keeps results and edited statuses', async () => {
  const board = readBoard(pmDir);
  assert.ok(board.cases.length > 100 && board.cases.every((c) => c.steps && c.expected));
  const before = (await ok('GET', 'export')).runs;
  await ok('POST', 'sync', board);
  const quiet = await ok('POST', 'sync', board);
  assert.deepEqual(quiet, { casesAdded: 0, casesChanged: 0, casesRetired: 0, ticketsAdded: 0, ticketsChanged: 0, keptStatus: [] });
  assert.deepEqual((await ok('GET', 'export')).runs, before);

  let s = await ok('GET', 'state');
  assert.equal(s.cases.filter((c) => c.source === 'spec' && !c.retired).length, board.cases.length);
  assert.ok(s.cases.find((c) => c.id === 'M-14').tickets.includes('B365-015'));

  const t = s.issues.find((i) => i.id === 'B365-015');
  await ok('PATCH', 'issues/B365-015', { status: 'Reopened', version: t.version });
  const changed = structuredClone(board);
  changed.tickets.find((x) => x.id === 'B365-015').status = 'Done';
  changed.cases = changed.cases.filter((c) => c.id !== 'M-10');
  const r = await ok('POST', 'sync', changed);
  assert.deepEqual(r.keptStatus, [{ id: 'B365-015', tracker: 'Reopened', board: 'Done' }]);
  assert.equal(r.casesRetired, 1);
  s = await ok('GET', 'state');
  assert.equal(s.issues.find((i) => i.id === 'B365-015').status, 'Reopened');
  assert.ok(s.cases.find((c) => c.id === 'M-10').retired);
});

test('runs, own cases and issues can be added and changed', async () => {
  await ok('POST', 'runs', { id: 'run-3', name: 'Third' });
  assert.equal((await call('POST', 'runs', { id: 'run-3', name: 'Again' })).status, 409);
  const active = (await ok('GET', 'state')).settings.activeRunId;
  await ok('PUT', 'settings/activeRunId', { value: 'run-3', version: active.version });
  await ok('POST', 'cases', { id: 'T-001', steps: 'Do', expected: 'See', roles: ['M', 'C'] });
  await ok('PATCH', 'cases/T-001', { steps: 'Do it', version: 1 });
  assert.equal((await call('PATCH', 'cases/M-11', { steps: 'x', version: 1 })).status, 400);
  await ok('POST', 'issues', { id: 'QA-001', title: 'New', testId: 'T-001' });
  const e = await ok('GET', 'export');
  assert.equal(e.activeRunId, 'run-3');
  assert.deepEqual(e.customTests.at(-1), { id: 'T-001', steps: 'Do it', expected: 'See', area: '', roles: ['C', 'M'] });
  assert.equal(e.issues.at(-1).testId, 'T-001');
});

test('words of the board', () => {
  assert.deepEqual(casesIn('M-10 to M-12, M-20 and M-9'), ['M-10', 'M-11', 'M-12', 'M-20', 'M-9']);
  assert.equal(boardStatus({ phase: 'test', blocked: 'x' }), 'Ready for retest');
  assert.equal(boardStatus({ phase: 'backlog', blocked: 'x' }), 'Blocked');
});
