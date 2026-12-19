---
tags: [engineering, qa]
updated: 2026-12-19
---
# Testing and release gates (iOS and Android)

Sherwin's plan (2026-12-19): test with his paid Gemini, then a small-scale run. The version for the run must not fail on iOS or Android.
No software is 100 % fail-proof. We make failure **rare, visible and recoverable**. This note adds to [[Dev QA Deployment UIUX]].

## How we use Gemini
| Use | Tool | Output |
|---|---|---|
| Write test cases from the plan | Gemini (chat) with the vault notes and the prototype | Test case list per flow (steps + expected result). Claude reviews and adds them to the repo. |
| Explore the Android app like a user | **Firebase App Distribution – App Testing agent** (Gemini). Write goals in plain English, e.g. "Place a food order and track it" | Step screenshots, pass/fail, found crashes |
| Real-device runs | **Firebase Test Lab** (Android and iOS devices) | Robo test + our integration tests on many phones |
| Help in the IDE | Gemini in Android Studio | Explains crashes, suggests fixes (Claude reviews every change) |
| Second opinion review | Gemini reviews a PR after Claude's `/code-review` | Extra findings only. Sherwin still approves. |

Rule: AI test results are evidence, not proof. A flow passes only when the automated test **and** one human run pass.

## Failure types we must handle
| Failure | What the app must do | Test |
|---|---|---|
| No signal / slow 3G | Show offline state. Queue actions with the same idempotency key ([[No double actions]]). | Network throttle in Test Lab, airplane mode |
| App killed in the background (Xiaomi, Oppo, Vivo, Realme battery savers) | Push still arrives. Rider delivery resumes from the server state. | Real devices of these brands |
| Process death while on a form | Restore the screen state | Android "Don't keep activities" |
| Permission denied (location, notifications, mic) | Explain why. Link to settings. Never crash. | Deny each permission |
| Push token changes | Save the new token on app start | Reinstall test |
| Wrong phone clock | Use server time for timers (deposit, gates) | Change device time |
| Small screen / big text | No overflow at 130 % text on a 360-dp-wide phone | Golden tests |
| Old app version | Server sends "update required" below `min_app_version` | Force-update test |
| iOS incoming call while locked | CallKit rings ([[Calls with WebRTC]]) | Real iPhone |
| Server error | Friendly error + retry. Sentry gets the details. | Fault injection on staging |

## Supported devices
| Platform | Minimum | Test on |
|---|---|---|
| Android | 8.0 (API 26) — confirm against the Flutter version we use | 2 GB RAM phone, mid phone, 3 Chinese brands, 1 tablet |
| iOS | 15 — confirm against the Flutter version we use | Oldest supported iPhone, a recent iPhone, 1 iPad |

## Release gates (all must pass)
| Gate | Pass when |
|---|---|
| G1 CI | Analyze, unit, widget, golden, SQL tests green |
| G2 Integration | All flows pass on Test Lab (Android + iOS) |
| G3 Gemini exploration | App Testing agent goals pass; every crash found is fixed |
| G4 Manual | 30-min smoke test on the device list |
| G5 Load | LT1 and LT4 pass ([[Scale to 10000 users]]) |
| G6 Closed test | 7 days, **crash-free users ≥ 99.5 %**, no S1/S2 bug |
| G7 Rollout | Staged rollout. **Stop** if crash rate > 1 % or an S1 appears. |

## Small-scale run (pilot)
| Step | Who | Length |
|---|---|---|
| 1. Internal test | Sherwin + 3 friends, test accounts | 3 days |
| 2. Closed test (Play) + TestFlight | 3 restaurants, 5 riders, 20 customers in Calapan | 2 weeks |
| 3. Fix list | Top 5 problems from the run | 1 week |
| 4. Open to the public in Calapan | Staged rollout | 2 weeks |

## Tasks
| # | Task | Phase |
|---|---|---|
| T1 | Firebase project, App Distribution, Test Lab | [[Phase 0 - Setup]] |
| T2 | Gemini test case list → repo | [[Phase 3 - Food]] |
| T3 | App Testing agent goals for each flow | [[Phase 6 - Test and launch]] |
| T4 | Gates G1–G7 in the release checklist | [[Phase 6 - Test and launch]] |
