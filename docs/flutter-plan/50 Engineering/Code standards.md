---
tags: [engineering, quality]
updated: 2026-12-19
---
# Code standards (senior level)

## The prototype is not the product
The prototype (`apps/prototype`) shows **what** to build. It is not the code we ship.
It uses global singletons, sample data, timers that fake the server and very large files. The real apps follow the rules below.

| Keep from the prototype | Rewrite |
|---|---|
| Screens, flows, texts, colors, theme tokens | State (globals → Riverpod) |
| Widget designs (cards, chips, Blink, ActionButton idea) | Data (mock → API clients) |
| Business rules found in the prototype (gates, deposit, hand-off) | Files over 400 lines → split by feature |
| Tests as specs | Fake timers → server jobs |

## Architecture (each app)
```
features/<feature>/
  data/       API client calls, DTOs (freezed), repository
  domain/     pure Dart: entities, rules (no Flutter import)
  state/      Riverpod notifiers (AsyncNotifier)
  screens/    widgets only, no business logic
```
1. A widget never calls the API. It reads a provider.
2. Business rules (fee, gates, deposit timer, allowed transitions) live in `domain/` and in the database function. The app copy is for display only. **The server decides.**
3. Errors: one `AppFailure` sealed class (network, auth, validation, conflict, server). Screens show one error widget for each kind.
4. Dependency rule: `screens → state → domain ← data`. No other direction.

## Rules for every file
| Rule | Limit |
|---|---|
| File length | ≤ 400 lines (widgets ≤ 250) |
| Function length | ≤ 40 lines |
| Widget build method | ≤ 80 lines; split into private widgets, not helper functions that return widgets |
| Parameters | ≤ 5; else use a class |
| Nesting | ≤ 4 levels of `if` / loops |
| Magic numbers / strings | None. Use constants, theme tokens or l10n keys |
| Comments | Explain **why**, not what. Public APIs have doc comments |

## Tools (CI blocks the merge if one fails)
- Lints: `very_good_analysis`, zero warnings.
- Format: `dart format --line-length 160`.
- Tests: unit + widget + golden. Coverage ≥ 80 % for `domain/` and `state/`, ≥ 60 % overall.
- Back-end: `deno lint`, `deno test`, pgTAP for SQL functions and RLS.
- Secret scan, dependency audit ([[Security]]).

## Naming
- One word for one thing ([[Writing rules]]): `order`, not booking/transaction. `rider`, not driver.
- Files `snake_case.dart`, classes `PascalCase`, providers `somethingProvider`.
- Status names are the same in app, API and database ([[Overview]]).

## Pull request checklist
1. One feature or fix per PR. Under 400 changed lines when possible.
2. Title says what and why. Links the phase task (for example ND4).
3. Tests added or changed. CI green.
4. Screenshots for UI changes (phone + web).
5. No new warning, no TODO without an issue link.
6. Migrations: forward-only, tested on a copy of staging data.
7. Review: Claude runs `/code-review` on every PR. Sherwin approves the merge.

## Refactor plan for existing code
| Code | Action |
|---|---|
| React PWA (`src/`) | Freeze. Bug fixes only until the Flutter pilot passes. |
| Edge functions (`supabase/functions`) | Add `_shared` helpers: auth check, role check, schema validation, idempotency, error format. Move each function to them. |
| SQL | Move status changes into `order_transition` ([[Backend plan]]). |
| Prototype | Keep as the clickable spec. Do not import it into the real apps. |
