#!/usr/bin/env node
// The QA tracker database from the command line, for people and every AI tool.
// Node 20+, no dependencies. The API is in infra/qa-tracker.
import { createHash, randomBytes } from 'node:crypto';
import { spawnSync } from 'node:child_process';
import { existsSync, readFileSync, writeFileSync } from 'node:fs';
import { homedir } from 'node:os';
import { dirname, join } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { parseArgs } from 'node:util';
import { openProject } from './lib.mjs';

const HELP = `QA tracker: one database for every tool. The repo is public: never save its records or keys here.

  status                          Active run: counts, and what failed or is pending
  show CASE                       Steps, tickets and all results of one case (M-14)
  list [--status S] [--run R]     Results of a run
  set CASE:ROLE STATUS [--note N] [--run R]
                                  Save a result. ROLE is C, R, M or A (customer, rider, merchant, admin).
                                  STATUS is untested, pending, pass, fail, blocked or skipped
  add-run ID --name N [--build B] [--platform P] [--activate]
  log [--since ID]                Who changed what
  sync                            Send the cases of the QA spec and the tickets of pm/ to the tracker
  export FILE                     Save a backup (same format as the tracker's own export)
  import FILE --label L           Add a tracker backup (owner key)
  add-key NAME --access write     Make a key for a tool and print it one time (owner key)
  revoke-key NAME                 Stop a key (owner key)

Key: add --harness codex (or claude-code, antigravity...) to read byahe365-qa-key-codex.txt
in your home folder, or set QA_TRACKER_KEY. Use only your own key. Only save a pass for a test that really ran.
`;

const root = dirname(fileURLToPath(import.meta.url));
class QaError extends Error {}
const stop = (message) => { throw new QaError(message); };

/** Words in a case that show which apps it needs. A person can change the roles in the tracker. */
const ROLE_WORDS = {
  C: /\bcustomers?\b/i,
  R: /\briders?\b/i,
  M: /\b(merchants?|stores?|restaurants?)\b/i,
  A: /\b(staff|CSR|admin|manager|executive|reviewer)\b/i,
};

/** The manual cases of the QA spec: | M-10 | steps | expected | under a ### heading. */
export function readCases(spec) {
  const cases = [];
  let area = '';
  for (const line of spec.split('\n## Manual tests\n')[1]?.split('\n## ')[0].split('\n') ?? []) {
    if (line.startsWith('### ')) area = line.slice(4).trim();
    const cells = line.split(/(?<!\\)\|/).map((c) => c.trim().replaceAll('\\|', '|'));
    if (!/^M-\d+$/.test(cells[1] ?? '')) continue;
    if (cells.length !== 5) stop(`${cells[1]} in the QA spec does not have 3 columns.`);
    const [, id, steps, expected] = cells;
    cases.push({ id, area, steps, expected, roles: Object.keys(ROLE_WORDS).filter((r) => ROLE_WORDS[r].test(`${steps} ${expected}`)) });
  }
  return cases;
}

/** The words that the hosted tracker already uses for a ticket. */
export const boardStatus = (t) =>
  t.phase === 'done' ? 'Done' : t.phase === 'test' ? 'Ready for retest' : t.blocked ? 'Blocked' : ['plan', 'build', 'review'].includes(t.phase) ? 'In progress' : 'Open';

const ticketType = (t) =>
  ({ bug: 'Bug', feature: 'Feature' })[t.type] ?? (t.priority === 'P4' && t.phase !== 'test' ? 'Dependency' : 'Task');

/** "M-10 to M-13" counts as all four. */
export function casesIn(text) {
  const found = new Set();
  for (const [, a, b] of text.matchAll(/\bM-(\d+)(?:\s+to\s+M-(\d+))?/g)) {
    for (let n = +a; n <= +(b ?? a); n++) found.add(`M-${n}`);
  }
  return [...found];
}

export function readBoard(pmDir) {
  const pm = openProject(pmDir);
  const spec = readFileSync(join(pmDir, 'specs', 'qa-spec.md'), 'utf8');
  const features = Object.fromEntries([...readFileSync(join(pmDir, 'specs', 'project-spec.md'), 'utf8')
    .matchAll(/^### (F-\d+): (.+)$/gm)].map(([, id, name]) => [id, name.trim()]));
  return {
    specVersion: /^version: (.+)$/m.exec(spec)[1],
    cases: readCases(spec),
    tickets: pm.listTickets().map((t) => ({
      id: t.id, title: t.title, type: ticketType(t), priority: t.priority, status: boardStatus(t), phase: t.phase,
      area: t.feature ? `${t.feature} · ${features[t.feature] ?? ''}` : '',
      detail: [t.description, t.acceptance.length && `Done when: ${t.acceptance.join('; ')}`, t.blocked && `Blocked: ${t.blocked}`].filter(Boolean).join('\n\n'),
      cases: casesIn(JSON.stringify([t.description, t.acceptance, t.blocked, t.history.map((h) => h.note)])),
    })),
  };
}

async function main() {
  const text = { type: 'string' };
  const { values: o, positionals: [cmd, a, b] } = parseArgs({
    allowPositionals: true,
    options: { status: text, run: text, note: text, name: text, build: text, platform: text, since: text, label: text, access: text, harness: text, activate: { type: 'boolean' }, help: { type: 'boolean' } },
  });
  if (!cmd || o.help || cmd === 'help') return console.log(HELP);

  const base = process.env.QA_TRACKER_URL ?? 'https://qa-api.byahe365.com';
  const keyFile = o.harness && join(homedir(), `byahe365-qa-key-${o.harness}.txt`);
  const key = (keyFile && existsSync(keyFile) && readFileSync(keyFile, 'utf8').trim())
    || process.env.QA_TRACKER_KEY
    || stop(o.harness ? `No key. Save it in ${keyFile} or set QA_TRACKER_KEY.` : 'Say who you are, for example --harness codex, or set QA_TRACKER_KEY.');
  const api = async (method, path, send) => {
    let res;
    try {
      res = await fetch(`${base}/v1/${path}`, { method, headers: { authorization: `Bearer ${key}`, 'content-type': 'application/json' }, body: send && JSON.stringify(send) });
    } catch (e) { return stop(`Could not reach ${base}: ${e.cause?.message ?? e.message}`); }
    const out = await res.json().catch(() => ({ message: `HTTP ${res.status}` }));
    if (!res.ok) stop(out.message + (out.current ? `\nNow saved: ${JSON.stringify(out.current)}` : ''));
    return out;
  };
  const line = (r) => `${`${r.case_id}:${r.role}`.padEnd(10)} ${r.status.padEnd(8)} ${r.note.replace(/\s+/g, ' ')}`;
  const pickRun = (s) => {
    const id = o.run ?? s.settings.activeRunId?.value;
    return s.runs.find((r) => r.id === id) ?? stop(`Run "${id ?? ''}" does not exist. Runs: ${s.runs.map((r) => r.id).join(', ')}`);
  };

  switch (cmd) {
    case 'status':
    case 'list': {
      const s = await api('GET', 'state');
      const run = pickRun(s);
      const rows = s.results.filter((r) => r.run_id === run.id);
      if (cmd === 'list') return rows.filter((r) => !o.status || r.status === o.status).forEach((r) => console.log(line(r)));
      const counts = {};
      for (const r of rows) counts[r.status] = (counts[r.status] ?? 0) + 1;
      const tested = new Set(rows.filter((r) => r.status !== 'untested').map((r) => r.case_id));
      console.log(`${run.name} (${run.id}) · ${run.build}\n${Object.entries(counts).map(([k, n]) => `${k} ${n}`).join(' · ')}`);
      console.log(`Cases with no result in this run: ${s.cases.filter((c) => c.source !== 'tracker' && !c.retired && !tested.has(c.id)).length}\n`);
      return rows.filter((r) => !['pass', 'untested', 'skipped'].includes(r.status)).forEach((r) => console.log(line(r)));
    }
    case 'show': {
      const s = await api('GET', 'state');
      const c = s.cases.find((x) => x.id === a) ?? stop(`${a ?? 'CASE'} does not exist.`);
      console.log(`${c.id} · ${c.area} · roles ${c.roles.join(', ') || '-'}${c.retired ? ' · RETIRED' : ''}\nSteps: ${c.steps}\nExpected: ${c.expected}\nTickets: ${c.tickets.join(', ') || '-'}\n`);
      return s.results.filter((r) => r.case_id === c.id).forEach((r) => console.log(`${r.run_id}  ${line(r)}  (${r.updated_by}, ${r.tested_at ?? 'no time'})`));
    }
    case 'set': {
      const [caseId, role] = (a ?? '').split(':');
      if (!role || !b) stop('Use: set M-14:C pass --note "..."');
      const s = await api('GET', 'state');
      const run = pickRun(s);
      const old = s.results.find((r) => r.run_id === run.id && r.case_id === caseId && r.role === role);
      const saved = await api('PUT', ['results', run.id, caseId, role].map(encodeURIComponent).join('/'), { status: b, note: o.note ?? old?.note ?? '', version: old?.version ?? 0 });
      return console.log(`Saved in ${run.id}: ${line(saved)}`);
    }
    case 'add-run': {
      const saved = await api('POST', 'runs', { id: a, name: o.name, build: o.build, platform: o.platform });
      if (o.activate) {
        const now = (await api('GET', 'state')).settings.activeRunId;
        await api('PUT', 'settings/activeRunId', { value: saved.id, version: now?.version ?? 0 });
      }
      return console.log(`Added run ${saved.id}${o.activate ? ', now active' : ''}`);
    }
    case 'log':
      return (await api('GET', `changes?since=${Number(o.since ?? 0)}&limit=1000`)).changes
        .forEach((c) => console.log(`${c.id} ${c.at} ${c.actor} ${c.entity} ${c.entity_id} ${c.before ? `${c.before.status ?? ''} -> ` : 'new '}${c.after.status ?? ''}`));
    case 'sync': return console.log(JSON.stringify(await api('POST', 'sync', readBoard(root)), null, 2));
    case 'export': {
      if (!a) stop('Name a file outside the repository.');
      const data = await api('GET', 'export');
      writeFileSync(a, JSON.stringify(data, null, 2), { mode: 0o600 });
      return console.log(`Saved ${data.runs.length} runs, ${data.runs.reduce((n, r) => n + Object.keys(r.results).length, 0)} results, ${data.issues.length} issues`);
    }
    case 'import': {
      if (!a || !o.label) stop('Use: import FILE --label "Where it came from"');
      return console.log(JSON.stringify(await api('POST', 'import', { label: o.label, data: JSON.parse(readFileSync(a, 'utf8')) }), null, 2));
    }
    case 'add-key': {
      const made = `qa_${randomBytes(32).toString('hex')}`;
      await api('PUT', `keys/${encodeURIComponent(a ?? '')}`, { access: o.access ?? 'write', sha256: createHash('sha256').update(made).digest('hex') });
      return console.log(made);
    }
    case 'revoke-key': await api('DELETE', `keys/${encodeURIComponent(a ?? '')}`); return console.log(`Stopped ${a}`);
    default: return stop(`Unknown command "${cmd}".\n\n${HELP}`);
  }
}

if (import.meta.url === pathToFileURL(process.argv[1] ?? '').href) {
  // Node reads the proxy of a cloud container only when this is set at the start.
  if ((process.env.HTTPS_PROXY || process.env.https_proxy) && !process.env.NODE_USE_ENV_PROXY) {
    process.exit(spawnSync(process.execPath, process.argv.slice(1), { stdio: 'inherit', env: { ...process.env, NODE_USE_ENV_PROXY: '1', NODE_NO_WARNINGS: '1' } }).status ?? 1);
  }
  main().catch((e) => {
    if (!(e instanceof QaError) && !e.code?.startsWith?.('ERR_PARSE_ARGS')) throw e;
    console.error(e.message);
    process.exit(1);
  });
}
