---
tags: [engineering, security, plan]
updated: 2026-12-19
status: proposed
---
# Security plan

## Standards we follow
| Area | Standard | Level |
|---|---|---|
| Mobile apps | OWASP MASVS | L1 for all; L2 items for the Partner (rider) app and money screens |
| API and web | OWASP ASVS | Level 2 |
| API risks | OWASP API Security Top 10 | All items checked |
| Privacy | Philippine Data Privacy Act (RA 10173) + NPC rules | Required by law |

## 1. Login and sessions
| Rule | Value |
|---|---|
| Login system | **Supabase Auth** (no custom JWT code). Passwords hashed by Supabase (bcrypt). Old users: [[Backend changes]] M6. |
| Password rule | Min 8 characters. Block the 10,000 most common passwords. |
| Phone check | OTP by SMS (Semaphore) at sign-up, new device, reset. See [[SMS OTP (Semaphore)]]. |
| Access token | JWT, short life (set 15–60 min in Auth settings). |
| Refresh token | Rotates on each use, with reuse detection (built into Supabase Auth). |
| Token storage | Mobile: `flutter_secure_storage` (Keychain / Keystore). Web: memory + short refresh; strict CSP. |
| Login limits | 5 tries per account per 15 min, 20 per IP per 15 min. Then slow down. |
| Admin and CSR | **2-step login (TOTP app) required.** Session 8 h. |
| Log out | "Log out" and "Log out all devices" in Profile. |
| Delete account | In the app (store rule). Keep only what the law needs (orders for tax), without the name. |

## 2. Who can do what
- **RLS on every table**, deny by default. Policies by role and by owner.
- Every function checks: is this user allowed to touch **this** order or store? (stops IDOR/BOLA).
- One number, several roles (D38). Each role is a row in `core.account_roles`; SQL checks the role for every action (`core.has_role`), never editable user metadata. Staff numbers hold no other role.
- Merchant modes (D30) are UI modes, not more power. The server still checks the merchant id.
- The `service_role` key is only in server functions. Never in an app or in Git.
- RLS tests (pgTAP) for each role: customer, rider, merchant, CSR, admin, stranger.

## 3. Data protection
| Data | Rule |
|---|---|
| In transit | HTTPS only (TLS 1.2+), HSTS on our domains |
| At rest | Supabase disk encryption (default) |
| KYC IDs, deposit proofs | Private bucket, signed URL 5 min, only owner + admin/CSR |
| Phone numbers | Masked in the app (`0917•••4321`). Rider and store never see the full number. |
| Logs | No passwords, tokens, full phone numbers or ID numbers in logs |
| Secrets | GitHub encrypted secrets and Supabase secrets. `.env` never in Git. Gitleaks scan in CI. |
| Image uploads | WebP only, 2 MB max, check file bytes, re-encode, strip GPS data |

## 4. Keep data only as long as needed
| Data | Keep |
|---|---|
| Live rider location | 1 day |
| Chat text | 180 days after the order (longer while a report or ticket is open) |
| Chat images, deposit proofs | 90 days |
| KYC images | Partner: while active + 1 year. Customer: erased 30 days after deletion |
| All other records | Privacy Policy section 5 (D43) |
| Orders (no name after account delete) | 10 years (tax), confirm with accountant |

## 5. Mobile app hardening
- Build with `--obfuscate --split-debug-info`.
- No API secret in the app. Only the public anon key and URLs.
- Partner app: warn on rooted / jailbroken phones; block mock GPS.
- Later (Should): Play Integrity (Android) and App Attest (iOS) on order create and login.
- Hide KYC screens from screenshots and the app switcher.

## 6. Web app hardening
- Content Security Policy, no inline scripts from others, `frame-ancestors 'none'`.
- Cloudflare WAF managed rules and bot fight mode on `partners.` and `api.`.
- Admin portal on its own path with extra rate limits.

## 7. Abuse and fraud (cash only means fake orders are the main risk)
| Risk | Control |
|---|---|
| Fake COD orders | Phone OTP. New accounts: max 2 active orders and max ₱1,500 until 3 good deliveries. |
| Many cancels | Cancel rate over 30% in 7 days = admin review. |
| Rider keeps cash | Rider cash limit (for example ₱5,000) before remit. Admin sees cash on hand. |
| Chat abuse | Report (D23) + **Block user** (Apple requires it). Filter bad words. |
| Fake GPS | See [[Maps and routing]] §6. |
| Scraping and spam | Cloudflare rate limits per IP and per token. |

## 8. Supply chain
- Dependabot for pub, npm and GitHub Actions.
- `osv-scanner` in CI. Fail on high or critical.
- Pin versions in lock files. Review each new package before adding it.

## 9. Checks before launch
1. MobSF static scan of the APK and IPA.
2. OWASP ZAP scan of the web app and API.
3. Manual test of the API Top 10 (IDOR, mass assignment, rate limits).
4. RLS test suite green.
5. Fix every high and critical item.

## 10. Privacy law (RA 10173)
| Task | Owner |
|---|---|
| Name a Data Protection Officer (can be Sherwin at first) | Sherwin |
| Privacy notice and consent in sign-up | Claude drafts, Sherwin approves |
| Check NPC registration duty (we keep ID images = sensitive data) | Sherwin (ask NPC or a lawyer) |
| Breach plan: tell NPC and affected people **within 72 hours** | Runbook in [[Deployment and release]] |

## 11. Backups and recovery
- Supabase daily backups (Pro) + our own nightly `pg_dump` to Cloudflare R2. Add Point-in-Time Recovery later, when order volume needs it ([[Lean budget]]).
- Test a restore to a new project once a month.
- Targets (pilot): lose at most 1 day of data, back online in 4 h. With PITR later: at most 5 min.

Related: [[Back-end plan]], [[Scale to 10000 users]], [[QA and testing]].
