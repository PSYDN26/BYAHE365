---
tags: [engineering, quality, plan]
updated: 2026-12-19
status: proposed
---
# Code standards (senior level)

The prototype proves the screens. It is **not** the production code. Production is a clean rebuild that reuses the prototype's look, under the rules below.

## 1. Repo layout
See [[Folder structure]] (the only layout).

## 2. Layers inside each feature
| Layer | Has | May use |
|---|---|---|
| presentation | screens, widgets, controllers (Riverpod) | application |
| application | use cases ("place order", "confirm deposit") | domain |
| domain | entities, value objects, rules (pure Dart, no Flutter) | nothing |
| data | repositories, DTOs, API calls | domain |

Rules:
1. Widgets do not call the API. They call a controller.
2. Domain code has no Flutter import. It has 90%+ test coverage.
3. Errors are typed (`sealed class Failure`). No raw exceptions reach a widget.
4. Models are immutable (`freezed`). Money is `int` centavos, never `double`.
5. Time is UTC in data, local time only on screen.

## 3. Dart and Flutter rules
| Rule | Tool |
|---|---|
| Lints | `very_good_analysis` + `strict-casts`, `strict-inference`, `strict-raw-types` |
| Format | `dart format` (CI fails if not formatted) |
| State | Riverpod with code generation |
| Routes | `go_router` typed routes; redirect by role |
| Text | No hard-coded words in widgets. Use ARB files (English now, Filipino later). |
| Colors, sizes | Only from `byahe_ui` tokens. No hex codes in features. |
| Size | File ≤ 400 lines. `build()` ≤ 80 lines; split into widgets. |
| `dynamic` | Not allowed, except in JSON parsing code. |
| Comments | Explain **why**, not what. Public API has doc comments. |

## 4. Back-end rules
- TypeScript `strict`. Input checked with `zod`.
- One SQL migration per change. Never edit an old migration.
- Migrations are **expand → move → contract**, so old app versions keep working.
- Every SQL function and RLS policy has a pgTAP test.
- One API contract file (OpenAPI). App models are generated or checked against it.

## 5. Every pull request
| Check | Who |
|---|---|
| Small PR (aim < 400 changed lines), one purpose | Author |
| CI green: format, analyze, tests, build, security scan | CI |
| Code review (`/code-review`) + security review for auth, money, RLS | Claude |
| Screenshot or short video for UI changes | Claude |
| Approve and merge | **Sherwin** |
| Commit style | Conventional Commits (`feat:`, `fix:`, `chore:`) |

## 6. Definition of Done
1. The rule in [[01 Decisions]] is met.
2. Tests added (unit + widget; integration for a new flow).
3. Loading, empty, error and offline states exist.
4. No double action ([[No double actions]]).
5. Works at 200% text size and on a small phone.
6. Logs and errors go to Sentry, with no private data.
7. Vault note updated if behaviour changed.

## 7. Architecture notes (ADR)
Each big technical choice gets one short note in `90 Reference/ADR/` with: context, choice, other options, result.

Related: [[Dev workflow]], [[QA and testing]], [[UI and UX standards]].
