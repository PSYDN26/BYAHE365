---
tags: [architecture, realtime, calls]
updated: 2026-12-19
status: proposed
---
# Realtime and calls

## WebSocket vs WebRTC
| | WebSocket | WebRTC |
|---|---|---|
| What | One open line between the app and **our server** | A direct line **phone to phone** for voice/video |
| Byahe365 use | New order alerts, rider location, chat, status | **In-app voice calls** (D23) |
| Needs a server? | Yes (Supabase Realtime) | Yes, but small: a "signaling" step to connect, and a TURN relay when phones cannot reach each other directly |

So WebRTC does not replace WebSocket. We use both, and both can be almost free.

## Live updates (WebSocket)
Supabase Realtime is **included** in the Pro plan (10,000 connections, 2,500 messages/s). No extra cost. See [[Scale to 10000 users]].
Free self-host options (Centrifugo, Soketi) exist, but they add a server to run. Not needed.

## In-app voice calls (WebRTC) — nearly free
| Part | Pick | Cost |
|---|---|---|
| Call library | `flutter_webrtc` | Free |
| Signaling (ring, answer, hang up) | Supabase Realtime broadcast on `call:<order>` | Included |
| STUN (find a direct path) | `stun.cloudflare.com` | Free, no limit |
| TURN (relay when direct fails) | Cloudflare Realtime TURN | Free up to 1,000 GB/month, then $0.05/GB |
| Ring when app is closed | Android: FCM high-priority + full-screen call notification. iOS: PushKit VoIP push + CallKit | Free |

A voice call uses about 0.3–0.5 MB per minute. 1,000 GB is far more than a 10,000-user app needs.

## Call rules
- Only while the order is active (D23 time gate). Server gives a short-lived call token per order.
- Numbers stay hidden. No phone network (PSTN) is used, so there is no per-minute telco fee.
- Customer ↔ store (FOH only, D30) before pick-up; customer ↔ rider after (D28).
- Each call is logged (who, when, length). No audio is recorded.
- Fallback: if the call fails to connect in 30 s, show "Send a chat message instead".

Related: [[Back-end plan]], [[00 Compliance register]] (NTC note on VoIP).
