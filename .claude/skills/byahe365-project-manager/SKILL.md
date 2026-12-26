---
name: byahe365-project-manager
description: Use for any BYAHE365 work, to check project status first, manage tickets and phases, or change the project, tech or QA spec.
---

# BYAHE365 Project Manager

The BYAHE365 repository (`PSYDN26/BYAHE365`) holds three specs and a Kanban board in `pm/`. The files in git are the source of truth. The board is only a view of them.

If the repository is not on this machine, attach or clone it first. Run every command from its root. `node pm/pm.mjs help` lists all options.

The repository has its own copy of this skill in `.claude/skills/byahe365-project-manager/SKILL.md`. If the two differ, follow the repository's copy.

## What goes where

| Place | Holds |
| --- | --- |
| `AGENTS.md` | Hard rules, code layout, detailed status, known problems and the change log |
| `pm/tickets` | What to do next, who has it and what blocks it |
| `pm/specs` | Scope and features, stack, and how each feature is tested |
| `docs/flutter-plan` | The full plan and the numbered decisions |

## Before any work

1. Pull the latest `feat/free-kyc-cod`. All work goes on this one branch. Never make another branch or worktree unless Sherwin approves it first.
2. Read `AGENTS.md`, then run `node pm/pm.mjs status`.
3. Read the specs that bear on the task: `project-spec.md`, `tech-spec.md` and `qa-spec.md`.
4. If Sherwin asks how the project is doing, answer from these: what is moving, what is blocked and by whom, and what is next. Use a table.

If the request conflicts with a spec, say so and ask which one is right. Do not fill in an open question by guessing.

## Work on a ticket

Every change to the product has a ticket. Phases run in this order: backlog, plan, build, review, test, done.

```
node pm/pm.mjs add --title "Add support tickets" --feature F-15 --priority P1 --accept "A CSR can close a ticket" --harness claude-code
node pm/pm.mjs move B365-007 build --harness claude-code --note "Started"
node pm/pm.mjs update B365-007 --blocked "Sherwin to create the Firebase project"
```

- Move the ticket when you start a phase, under your own harness name: `claude-code`, `codex` (also for ChatGPT), `cursor`, `gemini-cli`, `copilot`, `antigravity`, or `human` for a person. Never record work under another harness's name.
- Priority is P1, P2 or P3 by importance. P4 is for work that waits on an account, a key or an answer from Sherwin, and for features that need it. P4 does not mean unimportant or out of scope. When the wait is over, give the ticket P1, P2 or P3 and clear its block.
- Take the ready tickets in order: P1, then P2, then P3.
- To take over a phase, move the ticket to the phase it is already in, with your name.
- Say in the note what was done or found. For Test, name the checks that ran and their result.
- If a check fails, move the ticket back to build with the reason.
- Move to done only when the acceptance points and the feature's checks in the QA spec pass.
- If a ticket is blocked, take the next one that is not. Do not wait.
- Delete a ticket only when Sherwin asks. For work that is dropped, ask first.

The repository is public. Never put a secret, an email address, a phone number, a real document or a private note in a ticket or a spec.

## Fix a bug

1. Add a ticket with `--type bug` for each bug, in the words of the person who found it, before changing code.
2. Find the cause, fix it, and add a test or a manual case to the QA spec that would have caught it.
3. Move the ticket to test. If Sherwin will test it, block the ticket on Sherwin, and do not record a test that did not run.
4. Move it to done when Sherwin confirms the fix or its checks pass.

## Change a spec

1. Edit the file in `pm/specs/`. Leave its front matter and change log alone.
2. Record the version:

```
node pm/pm.mjs spec bump project --level minor --note "Added F-18, coupons" --harness claude-code
```

Use `major` when scope or stack changes direction, `minor` for something added or changed, and `patch` for wording. If Sherwin edited a spec by hand, read the difference and record it the same way, with `--harness human`.

- A new feature gets a `### F-18: Name` heading in the project spec, a row in the QA spec's coverage table and at least one ticket.
- Change scope or stack only on Sherwin's decision. Record it in `docs/flutter-plan/01 Decisions.md` too.

## Needs Sherwin's approval first

Production deploys, paid services, real SMS codes, a new branch, and a Google Play release. The release also waits until every QA check passes.

## Finish

1. Run `node pm/pm.mjs validate` and fix what it reports.
2. Commit the `pm/` changes and the `AGENTS.md` update together with the work they describe. Start the message with the ticket id, and push to `feat/free-kyc-cod`.
3. If you can publish to Sherwin's claude.ai artifacts, run `node pm/pm.mjs build` and republish `pm/board/dist/index.html` to the existing board, https://claude.ai/artifact/3WKWevkG6C1sQaVcW9WA6J. Do not make a second one. If you cannot, say that the published board is behind.

The published board is read-only. To edit in a browser, run `node pm/pm.mjs serve` and open http://localhost:4173.
