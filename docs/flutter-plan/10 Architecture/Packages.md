---
tags: [architecture]
updated: 2026-12-19
---
# Packages

Check each version on pub.dev / npm in [[Phase 0 - Setup]]. Use the newest stable version. Review a new package before adding it ([[Security plan]] §8).

## Flutter (apps and shared packages)
| Need | Package | Note |
|---|---|---|
| State | `flutter_riverpod`, `riverpod_generator` | One provider per feature |
| Routes | `go_router` | Typed routes; redirect by role |
| Back-end | `supabase_flutter` | Auth, reads, realtime, storage |
| HTTP to functions | `dio` | Idempotency-Key, retry with backoff |
| Models | `freezed`, `json_serializable` | Code generation |
| Secure storage | `flutter_secure_storage` | Session on mobile |
| Map | `flutter_map` + vector tile layer for PMTiles | [[Maps and routing]] |
| Hex grid | `h3_flutter` | Res 9 |
| GPS | `geolocator` | Mock-location check |
| Background GPS | `flutter_background_service` (or similar) | Partner app only, active delivery only (D19) |
| Push | `firebase_messaging` | Android, iOS, web |
| Local alerts | `flutter_local_notifications` | High-priority channel, sound |
| Calls | `flutter_webrtc`, `flutter_callkit_incoming` | [[Realtime and calls]] |
| Sound (web POS) | `audioplayers` | New-order sound |
| Images | `image_picker`, `flutter_image_compress` | WebP before upload (D25) |
| Tables (web) | `data_table_2` | Admin lists |
| Crash/errors | `firebase_crashlytics`, `sentry_flutter` | |
| i18n | `intl` + ARB | English now, Filipino later |
| Lints | `very_good_analysis` | Strict mode |
| Tests | `mocktail`, `patrol`, `alchemist` | Unit/widget, device flows, goldens |
| Later (tickets) | `qr_flutter`, `mobile_scanner` | Not in this sprint (D11) |

## Edge Functions (TypeScript, Deno)
| Need | Package |
|---|---|
| Input checks | `zod` |
| DB | `@supabase/supabase-js` |
| Push | FCM HTTP v1 API (direct) |
| SMS | Semaphore REST API (direct) |
