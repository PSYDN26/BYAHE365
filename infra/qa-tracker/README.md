# QA tracker database

One Cloudflare D1 (SQLite) database holds the QA runs, results, notes and issues. The hosted QA tracker and every AI tool read and write it through the API at `https://qa-api.byahe365.com`.

This repository is public. Never commit a key, a backup or a tester's note.

## For AI tools

Use `node pm/qa.mjs` from the root of the repository. `node pm/qa.mjs help` lists the commands. Add `--harness codex` (your own name) to read the key from `byahe365-qa-key-codex.txt` in the home folder, or set `QA_TRACKER_KEY`. Each tool has its own key, so the log shows who made each change. Sherwin gives out the keys.

- Save `pass` only for a test that really ran. A passed CI check is not a manual pass.
- The test steps come from `pm/specs/qa-spec.md` and the tickets from `pm/tickets`. After you change either, run `node pm/qa.mjs sync`. It never touches results.
- "Someone changed this record" means that your copy is old. Read the record again, then decide.

## API

Send `Authorization: Bearer <key>`. Bodies and answers are JSON. An error has `error` and `message`.

| Call | What it does |
| --- | --- |
| `GET /v1/health` | `{ "ok": true }`, no key needed |
| `GET /v1/state` | `settings`, `runs`, `cases`, `results` and `issues`, each record with its `version` |
| `GET /v1/export` | The same format as the hosted tracker's "Export all records" |
| `GET /v1/changes?since=ID&limit=N` | The change log |
| `PUT /v1/results/RUN/CASE/ROLE` | `{ status, note, version }` |
| `POST /v1/runs`, `PATCH /v1/runs/ID` | `{ id, name, build, platform }`; a change also sends `version` |
| `POST /v1/issues`, `PATCH /v1/issues/ID` | `{ id, type, title, priority, status, area, detail, testId }` |
| `POST /v1/cases`, `PATCH /v1/cases/ID` | `{ id, area, steps, expected, roles }`. For M cases only `roles` can change |
| `PUT /v1/settings/KEY` | `{ value, version }`; `enabled`, `activeRunId` or `catalogRevision` |
| `POST /v1/sync` | Cases and tickets from `pm/`, sent by `pm/qa.mjs sync` |
| `POST /v1/import`, `/v1/keys` | Owner key only |

- **Status:** `untested`, `pending`, `pass`, `fail`, `blocked` or `skipped`.
- **Role:** `C` customer, `R` rider, `M` merchant, `A` admin and staff. `roles` of a case is a first guess from its text; an empty list means that nobody chose yet.
- **Version:** send the `version` that you read, or `0` for the first result of a case. If the record changed since then, the answer is 409 with `current`, and nothing is saved.
- **Person:** the hosted tracker can send `X-Tracker-Person` with a first name. Do not send an email address.
- Nothing can be deleted. To clear a result, save `untested`.

## Deploy

Run the workflow **QA tracker deploy** by hand. It tests, makes the database the first time, applies `migrations/` and deploys. The Cloudflare token needs **Account > D1 > Edit**. Cloudflare can put the database back to any minute of the last 30 days (D1 Time Travel).

Test on this computer: `npm ci && npm test`. To test with a real backup: `TRACKER_BACKUP=/path/outside/the/repo.json npm test`.
