// Reads and writes the project's specs and tickets. Plain files, no dependencies.
import { createHash } from 'node:crypto';
import { existsSync, mkdirSync, readFileSync, readdirSync, rmSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';

export const SPECS = ['project', 'tech', 'qa'];
export const TYPES = ['feature', 'bug', 'chore', 'spec', 'test'];
export const PRIORITIES = ['high', 'medium', 'low'];
const EDITABLE = ['title', 'type', 'feature', 'priority', 'blocked', 'description', 'acceptance'];
const CHANGELOG = '\n## Change log\n';

export class PmError extends Error {}
const fail = (message) => { throw new PmError(message); };
const now = () => new Date().toISOString();

export function openProject(dir) {
  const ticketsDir = join(dir, 'tickets');
  const lastIdFile = join(ticketsDir, 'last-id.txt');
  const config = JSON.parse(readFileSync(join(dir, 'config.json'), 'utf8'));
  const phaseIds = config.phases.map((p) => p.id);
  const idPattern = new RegExp(`^${config.ticketPrefix}-\\d{3,}$`);

  const ticketPath = (id) => {
    if (!idPattern.test(id ?? '')) fail(`"${id}" is not a ticket id. Expected something like ${config.ticketPrefix}-001.`);
    return join(ticketsDir, `${id}.json`);
  };
  const save = (ticket) => {
    ticket.updated = now();
    writeFileSync(ticketPath(ticket.id), JSON.stringify(ticket, null, 2) + '\n');
    return ticket;
  };
  const oneOf = (value, allowed, label) => {
    if (!allowed.includes(value)) fail(`Unknown ${label} "${value ?? ''}". Use one of: ${allowed.join(', ')}.`);
  };
  const checkHarness = (h) => oneOf(h, config.harnesses, 'harness (add new ones to pm/config.json)');

  function checkFields(t) {
    if (typeof t.title !== 'string' || !t.title.trim()) fail('A ticket needs a title.');
    oneOf(t.type, TYPES, 'type');
    oneOf(t.priority, PRIORITIES, 'priority');
    for (const key of ['feature', 'blocked', 'description']) if (typeof t[key] !== 'string') fail(`${key} must be text.`);
    if (!Array.isArray(t.acceptance) || t.acceptance.some((a) => typeof a !== 'string')) fail('acceptance must be a list of text.');
    if (t.feature && !listFeatures().some((f) => f.id === t.feature)) fail(`Feature "${t.feature}" is not in the project spec.`);
  }

  function listTickets() {
    return readdirSync(ticketsDir).filter((f) => f.endsWith('.json'))
      .map((f) => {
        try { return JSON.parse(readFileSync(join(ticketsDir, f), 'utf8')); }
        catch (e) { return fail(`pm/tickets/${f} is not valid JSON: ${e.message}`); }
      })
      .sort((a, b) => a.id.localeCompare(b.id, 'en', { numeric: true }));
  }

  function getTicket(id) {
    const path = ticketPath(id);
    if (!existsSync(path)) fail(`${id} does not exist.`);
    return JSON.parse(readFileSync(path, 'utf8'));
  }

  function addTicket({ harness, note = '', ...input }) {
    checkHarness(harness);
    const ticket = { title: '', type: 'feature', feature: '', priority: 'medium', blocked: '', description: '', acceptance: [] };
    for (const key of EDITABLE) if (input[key] !== undefined) ticket[key] = input[key];
    checkFields(ticket);
    mkdirSync(ticketsDir, { recursive: true });
    // last-id.txt keeps a deleted ticket's number from being used again.
    const last = existsSync(lastIdFile) ? Number(readFileSync(lastIdFile, 'utf8')) || 0 : 0;
    const next = Math.max(last, ...listTickets().map((t) => Number(t.id.split('-').pop()))) + 1;
    const id = `${config.ticketPrefix}-${String(next).padStart(3, '0')}`;
    const at = now();
    const saved = save({ id, ...ticket, phase: phaseIds[0], history: [{ phase: phaseIds[0], harness, at, note }], created: at });
    writeFileSync(lastIdFile, `${next}\n`);
    return saved;
  }

  function updateTicket(id, input) {
    const ticket = getTicket(id);
    for (const key of EDITABLE) if (input[key] !== undefined) ticket[key] = input[key];
    checkFields(ticket);
    return save(ticket);
  }

  // Moving to the current phase is allowed: it hands that phase to another harness.
  function moveTicket(id, phase, harness, note = '') {
    oneOf(phase, phaseIds, 'phase');
    checkHarness(harness);
    const ticket = getTicket(id);
    ticket.phase = phase;
    ticket.history.push({ phase, harness, at: now(), note: String(note) });
    return save(ticket);
  }

  function deleteTicket(id) {
    const ticket = getTicket(id);
    rmSync(ticketPath(id));
    return ticket;
  }

  function readSpec(name) {
    oneOf(name, SPECS, 'spec');
    const file = `${name}-spec.md`;
    const text = readFileSync(join(dir, 'specs', file), 'utf8').replace(/\r\n/g, '\n');
    const match = text.match(/^---\n([\s\S]*?)\n---\n([\s\S]*)$/);
    if (!match) fail(`${file} needs front matter between --- lines.`);
    const meta = Object.fromEntries(match[1].split('\n').map((l) => [l.slice(0, l.indexOf(':')).trim(), l.slice(l.indexOf(':') + 1).trim()]));
    const at = match[2].indexOf(CHANGELOG);
    if (at < 0) fail(`${file} needs a "## Change log" section.`);
    const body = match[2].slice(0, at);
    const checksum = createHash('sha256').update(body.trim()).digest('hex').slice(0, 12);
    return { name, file, meta, body, log: match[2].slice(at + CHANGELOG.length), checksum, unversioned: checksum !== meta.checksum };
  }

  function bumpSpec(name, { level = 'minor', note, harness }) {
    oneOf(level, ['major', 'minor', 'patch'], 'level');
    checkHarness(harness);
    if (!note?.trim()) fail('Say what changed with --note.');
    const spec = readSpec(name);
    if (!spec.unversioned) fail(`${spec.file} has not changed since version ${spec.meta.version}. Edit it first.`);
    const parts = spec.meta.version.split('.').map(Number);
    const i = ['major', 'minor', 'patch'].indexOf(level);
    const version = parts.map((n, k) => (k < i ? n : k === i ? n + 1 : 0)).join('.');
    const date = now().slice(0, 10);
    const meta = { ...spec.meta, version, updated: date, checksum: spec.checksum };
    const front = Object.entries(meta).map(([k, v]) => `${k}: ${v}`).join('\n');
    const entry = `\n- **${version}** (${date}, ${harness}): ${note.trim().replace(/\s+/g, ' ')}`;
    writeFileSync(join(dir, 'specs', spec.file), `---\n${front}\n---\n${spec.body}${CHANGELOG}${entry}\n${spec.log.replace(/^\n+/, '')}`);
    return { name, version };
  }

  // Features are the "### F-00: Name" headings in the project spec.
  function listFeatures() {
    const { body } = readSpec('project');
    return body.split(/^### /m).slice(1).flatMap((part) => {
      const m = part.match(/^(F-\d+): (.+)/);
      if (!m) return [];
      const text = part.slice(m[0].length).split(/^## /m)[0].trim();
      return [{ id: m[1], name: m[2].trim(), summary: text.split(/\n\s*\n/)[0].replace(/\s+/g, ' ') }];
    });
  }

  function validate() {
    const problems = [];
    const check = (label, fn) => { try { fn(); } catch (e) { problems.push(`${label}: ${e.message}`); } };
    for (const name of SPECS) check(`${name} spec`, () => {
      const s = readSpec(name);
      if (s.unversioned) problems.push(`${s.file} changed since version ${s.meta.version}. Run: node pm/pm.mjs spec bump ${name} --note "what changed" --harness <you>`);
    });
    check('tickets', () => {
      for (const file of readdirSync(ticketsDir).filter((f) => f.endsWith('.json'))) check(file, () => {
        const t = JSON.parse(readFileSync(join(ticketsDir, file), 'utf8'));
        if (`${t.id}.json` !== file) fail(`id "${t.id}" does not match the file name.`);
        ticketPath(t.id);
        checkFields(t);
        oneOf(t.phase, phaseIds, 'phase');
        if (!Array.isArray(t.history) || !t.history.length) fail('history is empty.');
        t.history.forEach((h) => { oneOf(h.phase, phaseIds, 'phase'); checkHarness(h.harness); });
        if (t.history.at(-1).phase !== t.phase) fail('phase does not match the last history entry.');
      });
    });
    return problems;
  }

  function snapshot(extra = {}) {
    return {
      project: config.project, phases: config.phases, harnesses: config.harnesses, types: TYPES, priorities: PRIORITIES,
      features: listFeatures(), tickets: listTickets(), builtAt: now(),
      specs: SPECS.map((n) => {
        const s = readSpec(n);
        return { name: n, file: s.file, title: s.meta.title, version: s.meta.version, updated: s.meta.updated, unversioned: s.unversioned, text: `${s.body}${CHANGELOG}${s.log}` };
      }),
      ...extra,
    };
  }

  function renderBoard(extra) {
    const json = JSON.stringify(snapshot(extra)).replace(/</g, '\\u003c');
    return readFileSync(join(dir, 'board', 'board.html'), 'utf8').replace('"__PM_DATA__"', () => json);
  }

  return { config, listTickets, getTicket, addTicket, updateTicket, moveTicket, deleteTicket, readSpec, bumpSpec, listFeatures, validate, snapshot, renderBoard };
}
