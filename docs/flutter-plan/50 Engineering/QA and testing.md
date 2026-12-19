---
tags: [engineering, qa, plan]
updated: 2026-12-19
status: proposed
---
# QA and testing

## Test layers
| Layer | Tool | What | Target |
|---|---|---|---|
| Unit | `flutter test` | Domain rules: fee, deposit, cash due, state moves, time gates | 90% of domain code |
| Widget | `flutter test` | Each screen: loading, empty, error, success; double tap | Every screen |
| Golden | `alchemist` | Design system components, light theme, 3 phone sizes | Every component |
| Integration | `patrol` on emulator | Full flows on a real build | 10 core flows below |
| Back-end | pgTAP, Deno test | RLS per role, SQL functions, edge functions | Every table and function |
| Load | k6 | See [[Scale to 10000 users]] | Before launch and each big release |
| Security | MobSF, ZAP, manual | See [[Security plan]] §9 | Before launch |

## 10 core flows (must pass on every release)
1. Sign up with OTP, log in, log out, log out all devices, delete account.
2. Food order: browse → cart → "if not available" choice → place → merchant accept → rider pick-up → delivered → rate.
3. Item not available: merchant marks one item → new total → customer sees it struck out (D24).
4. Large order deposit: request → reminders → proof → FOH confirms → cash due is lower (D27).
5. No proof for 30 min → auto-cancel → customer gets push.
6. Store cancels after deposit → customer files a ticket → CSR closes it (D29).
7. Express parcel: quote (cheapest route) → book → deliver (D22).
8. Chat hand-off: store ↔ customer, then rider ↔ customer; each side sees only its part (D28).
9. POS + FOH on two devices: new order blinks on POS until Accept; FOH confirms a deposit (D30).
10. Admin: approve a deposit QR, edit homepage, change fare config.

## Device and browser list
| Group | Devices |
|---|---|
| Low-end Android (most riders) | 2–3 GB RAM, Android 10–12 (for example Redmi A-series, Samsung A0x) |
| Mid Android | Android 14–16 |
| iPhone | iPhone SE (small screen), one recent iPhone, latest iOS |
| Tablet (POS) | One Android tablet, one iPad |
| Web | Chrome, Edge, Safari (latest); 1366×768 and 1920×1080 |
Use Firebase Test Lab for more Android models.

## Real-world checks
- Slow network: 3G profile and network drop in the middle of checkout.
- GPS: fake route playback for rider tests; real ride in Calapan before launch.
- Push: app open, in background, and fully closed (Android and iOS).
- Sunlight: rider screens readable outside.
- Battery: 1 h of active delivery uses < 15% battery on a mid phone.

## Bugs
| Level | Meaning | Rule |
|---|---|---|
| S1 Blocker | Money wrong, data leak, crash on a core flow, double order | Stop release. Fix now. |
| S2 Major | Core flow broken but a workaround exists | Fix before release |
| S3 Minor | Non-core issue | Next release |
| S4 Cosmetic | Look only | When time allows |

## Release gate
A release goes out only when:
1. All 10 core flows pass on the device list.
2. No open S1 or S2.
3. Crash-free ≥ 99.5% in staging for 3 days.
4. Load test passed (big releases).
5. Sherwin signs off on staging.
6. During a staged rollout, **halt automatically** if the crash rate goes above 1%.

## Store test rule
Google Play personal account: **12 testers for 14 days** in a closed test before production ([[Store rules 2026]]). Start this as early as possible.

Related: [[No double actions]], [[Deployment and release]], [[Code standards]].
