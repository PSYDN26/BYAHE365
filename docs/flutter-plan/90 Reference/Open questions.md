---
tags: [questions]
updated: 2026-12-19
---
# Open questions

## Needed before implementation starts
| # | Question | Default if no answer |
|---|---|---|
| Q-E10 | Accounts and keys in [[Implementation start checklist]] | Phase 0 waits for them. |

## Needed before public launch
| # | Question | Default if no answer |
|---|---|---|
| Q-E7 | Company legal name, registration no., address, support phone/email, DPO full name | Placeholders stay; cannot publish legal docs |
| Q-E11 | Merchant commission %, rider pay formula, settlement cycle, refund channels | Pilot: no commission; rider pay = delivery fee |
| Q-E8 | Lawyer + accountant review of `60 Legal/` (NTC VoIP, senior/PWD discount, BIR) | Required before launch |
| Q-E5 | Outside penetration test budget | One test before public launch |

## Answered
| # | Question | Answer |
|---|---|---|
| Q1 | Accounts with many roles? | One number, several roles (D38, 2026-12-22; replaced D4). |
| Q2 | Ticket payment? | Tickets not in this sprint (D11). |
| Q4 | Apple account / iOS? | Android first, iOS in parallel (D13). |
| Q5 | Who builds it? | Sherwin + Claude (D14). |
| Q6 | MoSCoW defaults OK? | Yes (2026-12-16). |
| Q7 | One mobile app or two? | Two apps, one code base (D15, confirmed 2026-12-19). |
| Q-E2 | In-app calls? | WebRTC + Cloudflare TURN (P4). |
| Q-E3 | SMS OTP provider? | Semaphore (D32). |
| Q-E4 | DPO? | Sherwin (D31). |
| Q-E6 | Server budget? | Lean plan (P5). |
| Q-E1 | Supabase, one project? | Yes: D33, D34 (2026-12-19). |
| Q-E9 | Real users in old projects? | No, test data only (2026-12-19). No data copy. |
| Q-E12 | Routing server where? | Cloudflare Containers (D35). |
| Q3 | `byahe365.com` on Sherwin's Cloudflare? | Yes — account app.byahe365 (checked 2026-12-19). |
