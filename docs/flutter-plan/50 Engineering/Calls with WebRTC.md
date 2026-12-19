---
tags: [engineering, calls]
updated: 2026-12-19
---
# Calls with WebRTC (free)

Sherwin asked (2026-12-19): is there a free option, like WebRTC? **Yes.** This replaces the LiveKit pick in [[Backend plan]].

## How a WebRTC call works
WebRTC sends the voice **directly between the two phones**. It needs 3 small helpers:

| Helper | Job | What we use | Cost |
|---|---|---|---|
| Signaling | Phones swap "call offer / answer" messages | Supabase Realtime Broadcast channel `call:{order_id}` (already in our plan) | Included in Supabase |
| STUN | Tells each phone its public address | `stun:stun.cloudflare.com:3478` (Google STUN as backup) | Free, no limit |
| TURN | Relays the voice when a direct path is blocked (some mobile networks, CGNAT) | Cloudflare Realtime TURN | Free allowance of 1,000 GB per month (shared with their SFU), then $0.05 per GB |

Backup TURN: self-host `coturn` on the same small server as OSRM ([[Maps and routing]]).

## How much TURN do we use?
- Voice (Opus codec) uses about 40 kbit/s each way.
- A 3-minute relayed call ≈ 2 MB.
- About 20–30 % of mobile calls need TURN.
- 1,000 GB ≈ 500,000 relayed 3-minute calls per month. We stay inside the free allowance for a long time.

## Flutter parts
| Package | Use |
|---|---|
| `flutter_webrtc` | Audio call (Android, iOS, web) |
| `flutter_callkit_incoming` | Native incoming-call screen (CallKit on iOS, full-screen intent on Android) |
| FCM high-priority / APNs VoIP push | Wake the phone for an incoming call |

## Rules
1. The server gives **short-lived TURN credentials** (edge function `call-token`, valid 10 min). Never put the TURN key in the app.
2. `call-token` checks the chat gate: the order is ongoing and the caller may talk to that side (D26: only FOH and phone-only merchants; rider only after pick-up, D27).
3. Numbers stay hidden. The call uses user ids only.
4. The call ends when the gate closes (same as the prototype).
5. Log every call in `call_logs`: who, to whom, seconds. **No recording** (privacy, RA 10173).
6. If the call fails to connect in 20 s, show "Call failed. Send a chat message instead."

## Limits to know
- iOS: incoming calls need a VoIP push (PushKit) + CallKit to ring when the app is closed. Plan time for this in [[Phase 3 - Food]].
- Android: some phone brands kill background apps. The full-screen call notification must use a high-priority FCM message.
- Legal: in-app voice can count as a VoIP value-added service for NTC. See the legal pack `docs/legal/README.md` (NTC row). Ask counsel before public launch.

## Tasks
| # | Task | Phase |
|---|---|---|
| C1 | Cloudflare TURN key + `call-token` edge function | [[Phase 3 - Food]] |
| C2 | Signaling over Realtime Broadcast | [[Phase 3 - Food]] |
| C3 | CallKit / Android full-screen incoming call | [[Phase 3 - Food]] |
| C4 | Test on 3 networks (Globe, Smart, DITO) and Wi-Fi | [[Phase 6 - Test and launch]] |
