---
tags: [phase]
phase: 2
updated: 2026-12-19
---
# Phase 2 — Notifications and realtime (≈ 1 week)

Built early because alerts are very important (D7).

## Tasks
1. `device_tokens`, `notifications_outbox`, pgmq worker → FCM, `event_id` as message id.
2. Inbox screen; tap a push → right screen.
3. Realtime private channels: `store:<id>`, `order:<id>`, `chat:<order>` with RLS.
4. Android high-priority channel with sound; iOS critical setup checks.
5. Web POS sound ("Turn on sound" once).
6. Admin test page: "send a test push to this user".

## Done when
A test push reaches Android, iOS and web in all three app states, once, and also lands in the inbox.
