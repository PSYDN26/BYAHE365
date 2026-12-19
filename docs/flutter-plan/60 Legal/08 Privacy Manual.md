---
tags: [legal, internal, privacy]
updated: 2026-12-19
status: DRAFT — internal. For lawyer review.
---
# Privacy Manual (internal)

The NPC expects every personal information controller to have a privacy manual. This is Byahe365's.

## 1. Governance
| Role | Person | Duties |
|---|---|---|
| Data Protection Officer (DPO) | **Sherwin** ([[01 Decisions]] D31) | Owns this manual; NPC registration; answers data requests; leads breach response; yearly review |
| Compliance support | Claude (engineering) | Keeps security controls, logs and retention jobs working; drafts updates |
| CSR staff (future) | [NAMES] | Handle tickets and reports; sign confidentiality agreement; yearly privacy training |

## 2. Data inventory (data processing systems)
| System | Data | Location | Owner |
|---|---|---|---|
| Byahe365 customer app | Account, addresses, orders, chat, location (when used) | Supabase Singapore | DPO |
| Byahe365 Partner app | Rider account, KYC (sensitive), GPS trail, cash records | Supabase Singapore, private bucket | DPO |
| Partners website | Merchant KYC, staff accounts, menus, deposit QR | Supabase Singapore | DPO |
| SMS OTP | Phone number, message id | Semaphore (PH) | DPO |
| Push, crash reports | Device token, crash logs | Google Firebase, Sentry | DPO |
Register each with the NPC (Circular 2022-04) when registration reopens; register new systems within 20 days.

## 3. Privacy by design checklist (for every new feature)
1. What personal data does it need? Can it use less?
2. Is there a lawful basis? Is consent needed?
3. Who can see it (RLS role check)?
4. How long do we keep it? Is a deletion job set?
5. Is it in the privacy policy?
6. Run a short privacy impact note for anything with sensitive data or location.

## 4. Security measures
See [[Security plan]]. Key items: encryption in transit and at rest; role-based access and RLS; masked phones; private bucket and 5-minute signed links for IDs and proofs; admin 2-step login; audit log of staff access to personal data; backups; yearly security test.

## 5. Data subject requests
1. Request comes via app (Profile → Privacy) or dpo@byahe365.com.
2. Verify identity (OTP to the account phone).
3. Act within **15 days**: access/export (JSON + PDF summary), correct, delete/anonymize, object, withdraw consent.
4. Log the request and the answer.
5. If we refuse part (for example tax records), explain why in writing.

## 6. Breach response (72-hour rule)
| Time | Step |
|---|---|
| 0 h | Anyone who sees a possible breach tells the DPO at once. |
| 0–4 h | Contain: revoke keys, block access, take affected parts offline. Keep evidence (logs). |
| 4–24 h | Assess: what data, how many people, real risk of serious harm? Sensitive data or data that enables identity fraud = notifiable. |
| ≤ 72 h | If notifiable: notify the **NPC** and the **affected people** (what happened, what data, what we did, what they should do, DPO contact). |
| ≤ 5 days | Full report; fix root cause; update this manual. |
Keep a breach log, including non-notifiable incidents, for the yearly NPC report.

## 7. Retention schedule
See [[02 Privacy Policy]] §5. Deletion runs automatically by daily server jobs ([[Back-end plan]] §6). The DPO checks the job reports monthly.

## 8. Law enforcement requests
1. Accept only written requests with a legal basis (court order, warrant, or as the law allows).
2. DPO checks with a lawyer.
3. Give only the data asked for. Log it.
4. Preservation orders (RA 10175): preserve the named data and suspend its deletion jobs until released.

## 9. Training and review
- Everyone with admin access reads this manual and signs a confidentiality agreement.
- Yearly review of this manual, the privacy policy and the processor list.
