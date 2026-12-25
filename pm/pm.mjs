#!/usr/bin/env node
import { mkdirSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { parseArgs } from 'node:util';
import { openProject, PmError, PRIORITIES, SPECS } from './lib.mjs';
import { createBoardServer } from './server.mjs';

const HELP = `Project Manager: specs and tickets for every harness.

  status                                  Start here: versions, what is moving, what is next
  list [--phase P] [--feature F]          List tickets
  show ID                                 Show one ticket with its phase history
  add --title T --harness H               Create a ticket. Also: --type --feature --priority
                                          --description --blocked --accept (repeatable). Priority is P1 to P4
  update ID [same fields as add]          Change a ticket. --blocked "" clears a block
  move ID PHASE --harness H [--note N]    Move a ticket, recording who handles that phase
  delete ID --yes                         Delete a ticket (git keeps the old file)
  spec bump NAME --note N --harness H     Version an edited spec (project, tech or qa)
                                          --level major|minor|patch, minor by default
  validate                                Check every spec and ticket
  build                                   Write a read-only board to pm/board/dist/index.html
  serve [--port 4173]                     Open the editable board on this computer
`;

const root = dirname(fileURLToPath(import.meta.url));
const text = { type: 'string' };

function run() {
  const { values: o, positionals: [cmd, a, b] } = parseArgs({
    allowPositionals: true,
    options: {
      title: text, type: text, feature: text, priority: text, description: text, blocked: text, harness: text, note: text,
      phase: text, level: text, port: text, accept: { type: 'string', multiple: true }, yes: { type: 'boolean' }, help: { type: 'boolean' },
    },
  });
  if (!cmd || o.help || cmd === 'help') return console.log(HELP);
  const pm = openProject(root);
  const fields = { title: o.title, type: o.type, feature: o.feature, priority: o.priority, description: o.description, blocked: o.blocked, acceptance: o.accept };
  const line = (t) => `${t.id}  [${t.phase}] ${t.priority} ${t.title}${t.feature ? ` (${t.feature})` : ''} · ${t.history.at(-1).harness}${t.blocked ? `\n        Blocked: ${t.blocked}` : ''}`;

  switch (cmd) {
    case 'status': {
      const tickets = pm.listTickets();
      const last = pm.config.phases.at(-1).id;
      const first = pm.config.phases[0].id;
      const rank = (t) => PRIORITIES.indexOf(t.priority);
      console.log(pm.config.project);
      console.log(`\nSpecs (latest version is the source of truth)`);
      for (const n of SPECS) { const s = pm.readSpec(n); console.log(`  pm/specs/${s.file}  v${s.meta.version}, ${s.meta.updated}${s.unversioned ? '  EDITED, needs a version bump' : ''}`); }
      console.log(`\nTickets: ${pm.config.phases.map((p) => `${p.name} ${tickets.filter((t) => t.phase === p.id).length}`).join(' · ')}`);
      const section = (title, rows) => rows.length && console.log(`\n${title}\n${rows.map((t) => `  ${line(t)}`).join('\n')}`);
      section('In progress', tickets.filter((t) => ![first, last].includes(t.phase)));
      section('Ready to pick up', tickets.filter((t) => t.phase === first && !t.blocked).sort((x, y) => rank(x) - rank(y)));
      section('Waiting', tickets.filter((t) => t.phase === first && t.blocked));
      const problems = pm.validate();
      if (problems.length) console.log(`\nFix these\n  ${problems.join('\n  ')}`);
      return;
    }
    case 'list': return console.log(pm.listTickets().filter((t) => (!o.phase || t.phase === o.phase) && (!o.feature || t.feature === o.feature)).map(line).join('\n') || 'No tickets.');
    case 'show': return console.log(JSON.stringify(pm.getTicket(a), null, 2));
    case 'add': return console.log(line(pm.addTicket({ ...fields, harness: o.harness, note: o.note })));
    case 'update': return console.log(line(pm.updateTicket(a, fields)));
    case 'move': return console.log(line(pm.moveTicket(a, b, o.harness, o.note)));
    case 'delete':
      if (!o.yes) throw new PmError(`Add --yes to delete ${a}.`);
      return console.log(`Deleted ${pm.deleteTicket(a).id}.`);
    case 'spec': {
      if (a !== 'bump') throw new PmError('Use: spec bump project|tech|qa --note "what changed" --harness H');
      const r = pm.bumpSpec(b, { level: o.level, note: o.note, harness: o.harness });
      return console.log(`${r.name} spec is now version ${r.version}.`);
    }
    case 'validate': {
      const problems = pm.validate();
      if (problems.length) { console.error(problems.join('\n')); process.exitCode = 1; } else console.log('Specs and tickets are valid.');
      return;
    }
    case 'build': {
      const out = join(root, 'board', 'dist', 'index.html');
      mkdirSync(dirname(out), { recursive: true });
      writeFileSync(out, pm.renderBoard());
      return console.log(`Wrote ${out}`);
    }
    case 'serve': {
      const port = Number(o.port ?? 4173);
      const server = createBoardServer(pm);
      server.on('error', (e) => { console.error(e.code === 'EADDRINUSE' ? `Port ${port} is in use. Try --port ${port + 1}.` : e.message); process.exitCode = 1; });
      server.listen(port, '127.0.0.1', () => console.log(`Board: http://localhost:${port}`));
      return;
    }
    default: throw new PmError(`Unknown command "${cmd}". Run: node pm/pm.mjs help`);
  }
}

try { run(); } catch (e) {
  if (!(e instanceof PmError) && !e.code?.startsWith?.('ERR_PARSE_ARGS')) throw e;
  console.error(e.message);
  process.exitCode = 1;
}
