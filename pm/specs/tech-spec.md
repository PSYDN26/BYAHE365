---
title: Tech spec
version: 0.3.1
updated: 2027-01-01
checksum: 786ff739db61
---
# Tech spec

The stack and the rules for changing it. `AGENTS.md` holds the hard rules, the code layout, the current status and the known problems. This file does not repeat them.

## Stack

| Part | Choice | Decision |
| --- | --- | --- |
| Apps | Flutter 3.50 pub workspace, Riverpod 3, go_router 18 | D1, D15 |
| Customer app | `apps/customer`, `com.byahe365.app` | D15 |
| Rider app | `apps/partner`, `com.byahe365.partner` | D15 |
| Merchant and staff web | `apps/web`, Flutter Web | D3, D30 |
| Database and login | One Supabase project per environment, schemas `core` and `food` | D33, D34 |
| Server functions | Supabase Edge Functions (Deno) | D33 |
| SMS codes | Semaphore through the Send SMS hook | D32 |
| Routes and fees | OSRM on Cloudflare Containers | D22, D35 |
| Web hosting | Cloudflare Pages | D35 |
| Place search | Our own OpenStreetMap index in Supabase | 2026-12-22 |
| Push | Firebase Cloud Messaging. On for staging (Android and web, project `byahe365`, B365-044). iPhone waits for the APNs key and CallKit (B365-067), which need the Apple team. Real phones still to be tested (M-36, M-40, M-43) | D7 |
| Face match | YuNet (MIT) and SFace (Apache-2.0) from the OpenCV model zoo, run by our own small WebAssembly engine (`tools/face-engine`) in the Edge Function `kyc-face-check`. No paid service, no pictures to an AI company. `screen_brightness` (MIT) for the color step | Built, limits to be tuned |
| In-app calls | WebRTC with Cloudflare TURN. Built (B365-033). Android rings while closed through our own native code in `byahe_notify`, no extra package; iPhone needs CallKit (B365-067) | Built |

## Environments

| Environment | State |
| --- | --- |
| Local | `supabase start`, with test data only |
| Staging | Live. The only hosted database that agents may use |
| Production | Not made yet. The steps are in `docs/production-setup.md` |

## Where to read more

- `docs/flutter-plan/10 Architecture`: how each part works.
- `docs/flutter-plan/50 Engineering`: code, security and release rules.
- `supabase/README.md` and `supabase/DEPLOY.md`: migrations, functions and secrets.

## Working rules

- All work goes on `feat/free-kyc-cod`. There are no ticket branches. A new branch needs Sherwin's approval first.
- Start commit messages with the ticket id, such as `B365-027 Add support tickets`.
- Production, paid services and real SMS need Sherwin's approval.
- The repository is public. Never put a secret, a private contact detail or a real document in code, a ticket or a spec.
- Record a change to the stack here before writing the code that needs it.

## Project board

`pm/` has no packages to install and needs Node 20 or later. It is separate from the Flutter apps and from the old React app at the root.

| Path | What |
| --- | --- |
| `pm/pm.mjs` | The command line tool |
| `pm/tickets` | One JSON file per ticket |
| `pm/specs` | These three specs |
| `pm/board/board.html` | The board page. `node pm/pm.mjs build` fills it with data |

## Change log

- **0.3.1** (2027-01-01, claude-code): Firebase is on for staging; iPhone push waits
- **0.3.0** (2026-12-30, claude-code): Face match engine
- **0.2.1** (2026-12-29, claude-code): iPhone ringing is ticket B365-067
- **0.2.0** (2026-12-29, claude-code): In-app calls are built; Android ringing is native
- **0.1.0** (2026-12-25, claude-code): First version, drawn from docs/flutter-plan, AGENTS.md and Sherwin's later decisions.
