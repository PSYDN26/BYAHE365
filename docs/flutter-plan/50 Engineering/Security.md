---
tags: [engineering, security]
updated: 2026-12-19
---
# Application security

Standards we follow: **OWASP MASVS** (mobile app), **OWASP ASVS level 2** (web app and API) and the Philippine **Data Privacy Act (RA 10173)**.

## Top risks for Byahe365
| # | Risk | Example | Control |
|---|---|---|---|
| R1 | Account takeover | Stolen password, SIM swap | Rate limit login, lock after 5 fails for 15 min, OTP on new device, session list with "log out all" |
| R2 | Broken access | Rider reads another order's chat | RLS on every table, server checks role + order link on every call, tests per role |
| R3 | Fake deposit proof | Edited screenshot | Merchant must check its own account. Proof is advice only. Ref no. is unique per store. Admin sees repeat refs. |
| R4 | Fake GPS | Rider spoofs location to finish early | Check mock-location flag (Android), speed check between points, geofence at pick-up and drop-off |
| R5 | Abuse of calls/chat | Harassment, scams, sharing numbers | Hidden numbers, gate closes at end, report button, keyword filter for phone numbers and payment links (warn) |
| R6 | Data leak | KYC photos public | Private buckets, signed URLs (5 min), no PII in logs |
| R7 | API abuse | Bots create orders | Rate limits per user and per IP, device check (Play Integrity / App Attest) on sensitive calls |
| R8 | Secret leak | Service key in the app | No service keys in apps. Only the anon key. Secrets in Supabase secrets and CI secrets. |
| R9 | Merchant device misuse | Lost POS tablet | Per-device sessions (D25), owner can sign out a device remotely, auto-lock after 8 h |
| R10 | Insider misuse | Admin browses chats | Admin reads chat only through a ticket or report. Every admin read writes an audit row. |

## Controls by area
### Login and sessions
- Own login (D18). Passwords: Argon2/bcrypt (Supabase Auth). Minimum 8 characters, block common passwords.
- Access token 15 min. Refresh token rotates on each use. Reuse of an old refresh token logs out all sessions.
- Mobile: tokens in `flutter_secure_storage` (Keychain / Keystore). Web: refresh token in an httpOnly cookie on the partners domain.
- Merchant modes (D25): each device has its own session. Log out on one device does not log out others.

### API
- Every edge function: check JWT → check role → check the object belongs to the user → validate input with a schema (zod) → call the database function.
- Rate limits (start values): login 5/min/IP, order create 3/min/user, chat 30/min/user, uploads 10/hour/user.
- CORS only for our domains (B7).
- Errors give a code and a short text. Never a stack trace or SQL.

### Data
- Encrypt in transit (TLS 1.2+) and at rest (Supabase default).
- PII fields: name, phone, address, KYC, GPS. Keep only what we need. Retention: GPS raw 90 days, chat 1 year, KYC while the account is active + 5 years if the law asks.
- Logs: mask phone numbers and addresses.
- Data subject rights (RA 10173): export my data, delete my account. Build both before public launch.
- Register a Data Protection Officer with the NPC when the user count requires it. See [[Open questions]] Q-S1.

### Mobile app
- Release builds: code obfuscation (`--obfuscate --split-debug-info`), no debug logs.
- Certificate pinning for our API domains (with a backup pin).
- Root/jailbreak: warn only. Do not block (many riders use old phones).
- Play Integrity (Android) and App Attest (iOS) on order create, rider accept and deposit confirm.

### Web app (admin, merchant)
- Content Security Policy, HSTS, X-Frame-Options DENY.
- Admin: OTP on every login. Admin IP allow-list later.

### Supply chain
- Lock dependency versions (`pubspec.lock`, `deno.lock`). Dependabot alerts ON.
- CI runs `dart analyze`, secret scan (gitleaks) and dependency audit on every PR.

## Security tests
| When | Test |
|---|---|
| Every PR | Lint, secret scan, RLS tests per role (pgTAP) |
| Every release | OWASP ZAP scan on staging API and web app |
| Before public launch | External penetration test (mobile + API). Fix all high and critical issues. |
| Every quarter | Restore a backup to a new project and check it |

## Incident plan (short)
1. Find: alerts from logs (many 401/403, many failed logins, error spike).
2. Contain: rotate keys, revoke sessions, turn off the affected feature with a feature flag.
3. Tell: NPC within 72 hours if personal data leaked (RA 10173). Tell the users.
4. Fix and write a short report.

## Tasks
| # | Task | Phase |
|---|---|---|
| S1 | Rate limits + login lock + session list | [[Phase 1 - Core and login]] |
| S2 | RLS for every table + pgTAP tests per role | [[Phase 1 - Core and login]], [[Phase 3 - Food]] |
| S3 | Private buckets, signed URLs, image re-encode | [[Phase 3 - Food]] |
| S4 | Obfuscation, pinning, Play Integrity / App Attest | [[Phase 6 - Test and launch]] |
| S5 | Data export / delete account | [[Phase 6 - Test and launch]] |
| S6 | Pen test + ZAP | [[Phase 6 - Test and launch]] |
