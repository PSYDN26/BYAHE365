---
tags: [questions]
updated: 2026-12-19
---
# Open questions

## Open
| # | Question | Default if no answer |
|---|---|---|
| Q3 | Is `byahe365.com` on Sherwin's current Cloudflare account? | If not, Sherwin gives access to the other Cloudflare account later. |
| Q-M1 | Self-host OSRM on a VPS (about ₱1,500–3,000/month), or pay a routing API? | Self-host OSRM. See [[Maps and routing]]. |
| Q-M2 | Map tiles for the pilot: MapTiler or Stadia (free tier, then paid)? | MapTiler, then own PMTiles before public launch. |
| Q-S2 | External pen test before public launch: budget OK? | Yes, one test before public launch. |
| Q-D1 | Host the web app on Cloudflare Pages? | Yes (domain is on Cloudflare, see Q3). |
| Q-DB1 | Approve D31: one new Supabase project instead of 3? Do the current projects hold only test data? | Yes to both. See [[Database choice]]. |
| Q-L1 | Company legal name, registration number, address, and the DPO's full name for the legal drafts? | Placeholders stay until given. |
| Q-L2 | Merchant commission %, rider platform fee, billing cycle? | Placeholders in the agreements. |
| Q-L3 | Lawyer for the legal review? | Needed before the pilot. |

## Answered (2026-12-16)
| # | Question | Answer |
|---|---|---|
| Q1 | Accounts with many roles? | One account for each role. Make sure of it in the backend. See [[Accounts and roles]]. |
| Q2 | How do customers pay for tickets? | Tickets are not in this sprint (D11). |
| Q3 | Own web domain? | Yes (D12). |
| Q4 | Apple developer account? | Test Android first. Build the iOS IPA at the same time (D13). |
| Q5 | Who builds it? | Sherwin and Claude (D14). |
| Q6 | MoSCoW defaults OK? | Yes. |

## Answered (2026-12-19)
| # | Question | Answer |
|---|---|---|
| Q7 | One mobile app or two (Customer + Partner)? | Sherwin: "choose the best for scaling and maintainability". Claude chose **two apps from one code base** (D15). Reasons in [[01 Decisions]] D15. |
| Q-B1 | In-app calls provider? | Free WebRTC (D34). |
| Q-S1 | DPO? | Sherwin (D32). |
| Q-P1 | Monthly budget? | Optimize to the lowest (D35, [[Budget]]). |
