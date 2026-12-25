import assert from 'node:assert/strict';
import { cpSync, existsSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { request } from 'node:http';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { afterEach, beforeEach, test } from 'node:test';
import { fileURLToPath } from 'node:url';
import { openProject } from '../lib.mjs';
import { createBoardServer } from '../server.mjs';

const source = fileURLToPath(new URL('..', import.meta.url));
let dir, pm;

beforeEach(() => {
  dir = mkdtempSync(join(tmpdir(), 'pm-'));
  for (const part of ['config.json', 'specs', 'board/board.html']) cpSync(join(source, part), join(dir, part), { recursive: true });
  mkdirSync(join(dir, 'tickets'));
  pm = openProject(dir);
});
afterEach(() => rmSync(dir, { recursive: true, force: true }));

const add = (extra) => pm.addTicket({ title: 'Try it', harness: 'codex', ...extra });
const editSpec = (name) => {
  const file = join(dir, 'specs', `${name}-spec.md`);
  writeFileSync(file, readFileSync(file, 'utf8').replace('\n## Change log\n', '\nOne more line.\n\n## Change log\n'));
};

test('a ticket can be created, read, updated and deleted', () => {
  const { id } = add({ feature: 'F-01' });
  assert.equal(id, 'B365-001');
  pm.updateTicket(id, { title: 'Renamed', blocked: 'Waiting' });
  assert.equal(pm.getTicket(id).title, 'Renamed');
  pm.updateTicket(id, { blocked: '' });
  assert.equal(pm.getTicket(id).blocked, '');
  pm.deleteTicket(id);
  assert.deepEqual(pm.listTickets(), []);
  assert.equal(add().id, 'B365-002', 'a deleted number is not reused');
});

test('each phase records its harness', () => {
  const { id } = add();
  pm.moveTicket(id, 'build', 'claude-code', 'Started');
  pm.moveTicket(id, 'build', 'cursor', 'Took over');
  assert.deepEqual(pm.getTicket(id).history.map((h) => [h.phase, h.harness]), [['backlog', 'codex'], ['build', 'claude-code'], ['build', 'cursor']]);
});

test('bad input is refused and nothing is written', () => {
  assert.throws(() => add({ title: ' ' }), /title/);
  assert.throws(() => add({ harness: 'nobody' }), /harness/);
  assert.throws(() => add({ feature: 'F-99' }), /project spec/);
  assert.throws(() => pm.getTicket('../config'), /not a ticket id/);
  assert.deepEqual(pm.listTickets(), []);
  const { id } = add();
  assert.throws(() => pm.moveTicket(id, 'shipping', 'codex'), /phase/);
});

test('an edited spec needs a new version', () => {
  editSpec('tech');
  assert.match(pm.validate().join(), /tech-spec\.md changed/);
  const before = pm.readSpec('tech').meta.version.split('.').map(Number);
  const { version } = pm.bumpSpec('tech', { note: 'One more line', harness: 'human' });
  assert.equal(version, `${before[0]}.${before[1] + 1}.0`);
  assert.ok(pm.readSpec('tech').log.trim().startsWith(`- **${version}**`));
  assert.deepEqual(pm.validate(), []);
  assert.throws(() => pm.bumpSpec('tech', { note: 'Again', harness: 'human' }), /has not changed/);
});

test('the board keeps ticket text out of the page markup', () => {
  add({ title: '</script><script>alert(1)</script> $& $1' });
  const html = pm.renderBoard();
  assert.ok(!html.includes('<script>alert(1)'));
  assert.ok(html.includes('$& $1'));
});

test('the server edits files and refuses other sites', async () => {
  const server = createBoardServer(pm);
  await new Promise((r) => server.listen(0, '127.0.0.1', r));
  const { port } = server.address();
  const call = (method, path, body, headers = {}) => new Promise((resolve, reject) => {
    const text = body ? JSON.stringify(body) : '';
    const req = request({ host: '127.0.0.1', port, method, path, headers: { 'content-type': 'application/json', 'content-length': Buffer.byteLength(text), ...headers } }, (res) => {
      res.resume().on('end', () => resolve(res.statusCode));
    });
    req.on('error', reject).end(text);
  });
  try {
    assert.equal(await call('GET', '/'), 200);
    assert.equal(await call('POST', '/api/tickets', { title: 'From the web', harness: 'human' }), 201);
    assert.equal(await call('POST', '/api/tickets/B365-001/move', { phase: 'plan', harness: 'human' }), 200);
    assert.equal(await call('PATCH', '/api/tickets/B365-001', { title: '' }), 400);
    assert.equal(await call('DELETE', '/api/tickets/B365-001', {}, { origin: 'https://example.com' }), 403);
    assert.equal(await call('GET', '/api/data', undefined, { host: 'example.com' }), 403);
    assert.equal(await call('POST', '/api/tickets', { title: 'x', harness: 'human' }, { 'content-type': 'text/plain' }), 400);
    assert.equal(pm.getTicket('B365-001').phase, 'plan');
    assert.equal(await call('DELETE', '/api/tickets/B365-001', {}), 200);
    assert.ok(!existsSync(join(dir, 'tickets', 'B365-001.json')));
  } finally { server.close(); }
});
