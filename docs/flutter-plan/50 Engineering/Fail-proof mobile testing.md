---
tags: [engineering, qa, mobile]
updated: 2026-12-19
status: proposed
---
# Fail-proof mobile testing (Android + iOS)

Sherwin's plan: test with his paid Gemini, then a small-scale run. This version must be fail-proof on iOS and Android.
"Fail-proof" here means: no crash on core flows, no lost or double orders, and safe recovery from bad network, low battery, app kill and phone restarts.

## 1. Where Gemini fits
| Tool | Platform | What it does | Cost / limit |
|---|---|---|---|
| **Firebase App Testing agent** (Gemini in Firebase) | **Android only** (preview) | You write test goals in plain English (or YAML). Gemini taps through the app on real devices and reports pass/fail with screenshots. | Free in preview: 200 test runs/month per Firebase project (each test × each device counts). |
| Gemini (your paid plan) | Any | Write test cases from our 10 core flows; review screenshots; write bug reports; generate test data. | Your plan |
| Gemini in Android Studio | Android | Help write and fix code-level tests | Included with Studio |

Gemini cannot drive iOS in Firebase today, so iOS uses scripted tests (below). Screens with `FLAG_SECURE` (we hide KYC screens) cannot be seen by the agent; test those by hand.

## 2. Test layers per platform
| Layer | Android | iOS |
|---|---|---|
| Unit + widget tests | `flutter test` in CI | Same (shared code) |
| Scripted flows | **Patrol** tests on Firebase Test Lab (real phones) | **Patrol** tests on Firebase Test Lab iOS (real iPhones) |
| AI exploratory | Firebase App Testing agent (Gemini) — 10 core flows in plain English | Manual exploratory on TestFlight |
| Store checks | Play Console **pre-launch report** (automatic crawl on many devices) | TestFlight + App Review |
| Crash watch | Crashlytics + Sentry | Crashlytics + Sentry |

## 3. "Break it" checklist (both platforms)
Each item must pass before the small-scale run.
1. Airplane mode in the middle of Place order → one order only after reconnect ([[No double actions]]).
2. Kill the app during checkout, deposit upload, and delivery → state restores correctly.
3. Phone restart during an active delivery → Partner app resumes tracking after login.
4. Battery saver on (Android) and Low Power Mode (iOS) → push still arrives; GPS still works during delivery.
5. Deny location, camera, notifications → app explains and still works where possible.
6. Text size 200%, dark mode on the phone → no cut text, still readable.
7. Very slow network (3G) → loading states, no frozen screens, retries work.
8. Two devices on one merchant account (POS + FOH) → no double accept; both update.
9. Old app version after a breaking change → "Please update" screen.
10. Time zone or clock wrong on the phone → server time is used for timers.
11. Push when app is open, in background, and closed (Android 10–16, iOS latest and one older).
12. Low storage and low RAM phone (2–3 GB) → no crash, images still load.
13. Xiaomi / Oppo / Vivo / Realme battery managers kill the Partner app in the background → the app guides the rider to allow "autostart / no battery limit"; tracking resumes.
14. iPhone locked and silent → incoming call still rings (CallKit) and push arrives.

## 4. Small-scale run (pilot stages)
| Stage | Who | Length | Exit rule |
|---|---|---|---|
| A. Internal | Sherwin + 3–5 friends, all roles | 1 week | All 10 core flows pass on real phones |
| B. Closed test | **12+ testers** (Play rule), TestFlight group | **14 days** | Crash-free ≥ 99.5%, no S1/S2 bugs |
| C. Pilot | 5–10 stores, 10–20 riders, 50–100 customers in Calapan | 2 weeks | No lost/double order; on-time ≥ 90%; complaints handled ≤ 2 days |
| D. Public | Android first, iOS after approval | — | Staged rollout 10% → 50% → 100% |

## 5. Safety nets in the app (so a bug does not stop the business)
- **Kill switch** per feature in `remote_config` (turn off chat images, deposits, Express, etc.).
- **Force update** screen with minimum version.
- Server is the source of truth for orders and timers; the app can always reload state.
- Crash-free and error-rate alerts to Sherwin's phone.

Related: [[QA and testing]], [[Deployment and release]], [[Lean budget]].
