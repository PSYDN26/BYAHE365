# Free KYC for cash-on-delivery and partner registration

Status: proposed implementation for staging; no paid KYC provider.

> **Changed on 2026-12-29 (D55, B365-081):** the selfie has no ID in the hand and is a guided live selfie. A customer whose phone checks all pass gets cash orders at once, with limits, before staff look (`core.cod_level` = `limited`). The phone reports the results and a changed app can fake them, so the limits matter. Riders and stores still need staff. Where the text below differs, this note wins.

> **Changed on 2026-12-30 (D56, B365-082):** gate 1 for every user is ID + live selfie with a face match on the server (Edge Function `kyc-face-check`). Score from 0.50 and all checks good = passed; under 0.25 or no face = sent back with a reason; the rest, and after 3 sent back in a day = staff. Riders and stores send their other papers only after gate 1, and people check those. The match runs on the server, so a changed app can't send its own score; the pictures still come from the app, so a changed app can send fake pictures, and the limits and the staff look stay. No face description is stored. Where the text below differs, this note wins.

## Product rules

| Account | Minimum evidence | Outcome |
| --- | --- | --- |
| Customer | Government photo ID + live selfie; human compares ID portrait, independently confirms live person | Account stays active for browsing; COD unlocks after approval; checkout must enforce eligibility on server |
| Delivery rider | Government photo ID, selfie, driver’s license, vehicle OR/CR and NBI clearance (existing rider requirements) | Pending review until evidence and live identity confirmation approved |
| Merchant | Owner's government photo ID, selfie, business permit, DTI/SEC registration and BIR 2303 (selfie added by D52, 2026-12-29) | Pending review until evidence and live identity confirmation approved; no storefront photo |

The person is verified once (D52): an approved ID and selfie count for every role on the number. One review covers all roles whose papers are complete, and staff send back only the bad papers.

Cash-only MVP: browsing is open to signed-in customers; no cash orders until KYC approval. Quotes can remain accessible. Do not make an inaccessible card or wallet alternative appear available.

## Zero-vendor-fee verification approach

* Flutter camera and existing WebP/JPEG compression; private Supabase bucket.
* Initial pilot: human compares ID portrait and selfie, checks document readability, consistency and validity, and confirms live applicant by an authorized in-person or supported video review. A selfie or camera capture hint is not proof of liveness. No automated result or promise of verified genuine ID. Browser capture hint may open a file picker.
* Optional enhancement: Google ML Kit on-device text recognition and face detection on Android/iOS for preflight assistance, not authentication, authenticity or individual recognition. Web requires separately tested equivalent or manual fallback. No automated face templates, scores or denials. Google ML Kit is available at no cost (https://developers.google.com/ml-kit/guides); detection does not recognize identities (https://developers.google.com/ml-kit/vision/face-detection).
* When scale justifies automated one-to-one face verification, evaluate commercially licensed model weights, accuracy across devices/skin tones/age, presentation attack detection, latency, hosting, privacy impact and independent validation. Do not use unvalidated models to enable COD or activate riders. Free model inference still has engineering/compute costs.
* No third-party ID upload, no biometric templates, no images in logs. No new vendor KYC fees; existing SMS, storage/egress quotas, operations, human review time still cost money.

## Workflow

Customer Profile > Verify for cash on delivery > notice acknowledgement > ID + selfie capture > submitted > manual review > approved or resubmit. A rejecting reviewer gives a non-sensitive usable reason, not an automatic fraud accusation. Provide accessible alternative identity checks and appeal via support. Partner onboarding uses same screen and role-specific evidence. Keep merchant approval separate.

## Server contract / data protection

* latest evidence per required type determines approval. Customer active status is not COD approval. Re-submission invalidates prior proof until checked. Deny client self-approval and timestamps; grant only necessary columns. No role escalation or public storage.
* Only authorized active admin manager/super-admin using MFA may review. Review exact latest evidence set, check original ID, record face comparison and live-person attestation when a review leaves both the ID and the selfie approved, for every role. No unattended decisions. Check reviewer, applicant status, role and exact evidence IDs server-side. Audit actor, decision, timestamp and evidence references, no raw PII in audit details.
* Future order-create transaction must reject COD until server eligibility is true and account active. For rider/merchant actions require current active state and approved required evidence. No client-supplied approval boolean.
* Display a versioned identity notice before upload, keep acknowledgement; DPO must finalize lawful basis, retention/deletion, access controls, data subject rights and appeals before pilot use. Restrict review access, prevent exposure in logs, remove orphan files and superseded evidence per approved retention schedule. Update account deletion to remove private KYC files; DB cascades alone do not delete storage objects.
* Existing docs/decision D6 is cash-only; this change adds the verification gate. No Apple, routing, SMS or payment-provider scope change.

## Release acceptance

1. Customer can submit only ID/selfie to own private path; unverified customer cannot create a COD order. After authorized human approval server gate allows COD. Reject/resubmit/suspend denies again.
2. Rider must provide entire existing set and live review, cannot self-activate.
3. Merchant sends ID, selfie and business papers, with the same face and live check (D52).
4. Anonymous, another applicant, CSR, merchant, or admin without MFA cannot review; reviewer decisions reference exact latest evidence. Missing files cannot be approved.
5. Android camera and web capture fallback tested; independent human review required, not branded as certified liveness. All evidence remains private. Test with synthetic images only.
6. CI passes Flutter and pgTAP; deploy migration to staging only after reviewed.
7. Implement order-create check in Phase 3 (there is no order-create endpoint in the existing Phase 1 branch); test direct API bypass. Complete KYC admin review UI and live-check operational workflow before production.
