---
tags: [engineering, cost]
updated: 2026-12-19
---
# Budget (optimized)

Sherwin asked (2026-12-19): why 150–250 per month? Can we go lower? **Yes.**

## Where a high number comes from
A $150–250 estimate assumes: 3 Supabase Pro projects (each extra project pays its own compute), a paid calls service, a paid VPS for maps, paid error tracking and paid tiles. Our plan removes most of these.

| Cost driver | Old assumption | Optimized |
|---|---|---|
| Supabase | 3 Pro projects | **1 Pro project** ([[Database choice]]). Dev and staging on Free. |
| Calls | LiveKit / Agora / Twilio | **WebRTC + Cloudflare free STUN/TURN** ([[Calls with WebRTC]]) |
| Routing (OSRM) | Paid 16 GB VPS | Small ARM VPS (Hetzner CAX-class, about €4–8) or Oracle Always Free |
| Map tiles | MapTiler paid plan | **Protomaps PMTiles on Cloudflare R2** (free egress; storage fits the free tier) |
| Error tracking | Sentry paid | Sentry free developer plan |
| Web hosting | Netlify paid | Cloudflare Pages free |
| SMS | Every login | Only sign-up, new device, reset ([[SMS OTP with Semaphore]]) |

## Monthly cost (USD, estimate, Dec 2026 prices — check before paying)
| Item | Pilot (≤ 1,000 users) | 10,000 users |
|---|---|---|
| Supabase Pro (includes $10 compute credit = Micro) | $25 | $25 |
| Supabase bigger compute (Small/Medium) | $0 | $15–60 |
| Supabase Realtime over 500 peak connections | $0 | ~$10 |
| OSRM server | $0–8 | $8–16 (2 small servers) |
| Tiles (R2 + CDN) | $0 | $0–5 |
| TURN | $0 | $0 |
| Push (FCM / APNs) | $0 | $0 |
| Error tracking, uptime | $0 | $0–26 |
| Web hosting | $0 | $0 |
| Domain | ~$1 | ~$1 |
| Apple developer ($99 per year) | ~$8 | ~$8 |
| **Total (no SMS)** | **≈ $35–45** (≈ ₱2,000–2,600) | **≈ $65–150** (≈ ₱3,800–8,700) |
| SMS OTP (₱1.12 + VAT each) | ~1,500 OTP ≈ ₱1,900 | ~8,000 OTP ≈ ₱10,000 |

Google Play: $25 one time. Not monthly.

## More ways to save
1. Stay on the Supabase **Micro** compute until the load test shows it is too small ([[Scale to 10000 users]]).
2. Customer tracking: Realtime only while the tracking screen is open. Polling (30 s) in the background. Fewer peak connections.
3. Images as WebP through the CDN. Less Supabase egress.
4. Route quote cache by H3 cell. Fewer OSRM calls ([[Maps and routing]]).
5. Load tests on staging: upsize compute for a few hours only (billed by the hour), then downsize.
6. SMS: longer sessions (30 days with refresh-token rotation) and trusted devices. Fewer OTPs.
7. Email OTP fallback with a free email tier for non-PH numbers.

## Rule
Turn on **spend caps / budget alerts** in Supabase, Cloudflare and the VPS. Alert Sherwin at 80 % of the monthly budget.
