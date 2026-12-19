---
tags: [engineering, cost]
updated: 2026-12-19
status: proposed
---
# Lean budget

Sherwin asked why the first estimate ($150–250/month) was high, and to optimize.

## Why the first estimate was high
It assumed, from day one: a Medium database ($60), Point-in-Time Recovery (an expensive add-on), two routing servers, a paid tile fallback, and paid monitoring. These are for a busy public launch, not for a pilot.

## What we cut, and how we stay safe
| Item | First plan | Lean plan | How we stay safe |
|---|---|---|---|
| Database compute | Medium $60 | **Micro (included in Pro)** for pilot, Small $15 at ~10k users | Load test decides when to step up. Step-up takes minutes. |
| Backups | PITR add-on | **Daily Supabase backups (included) + our own nightly `pg_dump` to Cloudflare R2** | Lose at most 1 day in the worst case; test restore monthly. Add PITR only when order volume makes 1 day too much. |
| Routing | 2 VPS, whole Philippines | **Cloudflare Container** (D35), `basic` 1 GiB, only the **Oriental Mindoro map**. Needs Workers Paid ($5) + usage (~$3–7). | Awake 6 AM–11 PM, may sleep at night. Second instance at public launch. |
| Place search | Photon server | **No search server.** PSGC lists + map pin + saved addresses (Postgres text search) | Fewer moving parts. |
| Map tiles | R2 + paid fallback | **Mindoro PMTiles on R2** (fits the free tier; R2 has free egress) | Fallback URL in remote config, only if needed. |
| Staging | Paid project | **Free Supabase project** | It sleeps when idle; fine for testing. |
| Web hosting | Cloudflare Pages | Cloudflare Pages **free** | — |
| Monitoring | Paid | **Sentry free + Firebase Crashlytics (free) + free uptime checker** | Enough for pilot volume. |
| Calls | Paid provider | **WebRTC + Cloudflare TURN free tier** ([[Realtime and calls]]) | — |
| Push | FCM | FCM **free** | — |

## Monthly cost (USD, estimate)
| Stage | Supabase | Routing VPS | Cloudflare | Other | **Total** |
|---|---|---|---|---|---|
| Testing now | Free | Local Docker | Free | — | **$0** |
| Small pilot (Calapan) | Pro $25 (Micro included) | in Cloudflare | Workers Paid $5 + container ~$3–7 | — | **≈ $33–37** |
| ~10,000 users | Pro $25 + Small $15 | in Cloudflare | $8–20 (2 containers, WAF) | — | **≈ $50–60** |
| Busy growth (many 10k peaks) | + Medium/Large, PITR | 2 VPS | WAF rules | — | $150+ (only when revenue supports it) |

**Not in the table (pay per use):**
- Semaphore SMS: 2 credits per OTP. Lower by sending OTP only at sign-up, new device and reset ([[SMS OTP (Semaphore)]]).
- Edge Function calls over 2 M/month: $2 per extra million.
- One-time / yearly: Google Play $25 once; Apple Developer $99 per year.

## What we must NOT cut (fail-proof rules)
1. Production stays on **Supabase Pro**, never the free plan (free pauses and has no backups).
2. Nightly off-site backup + monthly restore test.
3. Rate limits and OTP limits (they also protect the SMS budget).
4. Crash reporting on both apps.
5. Spend caps / budget alerts at 80% on Supabase, Cloudflare, the VPS and Semaphore credits.

Related: [[Database options]], [[Scale to 10000 users]].
