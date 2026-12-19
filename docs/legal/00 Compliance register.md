---
tags: [legal, compliance]
updated: 2026-12-19
status: draft — review by a Philippine lawyer and accountant before launch
---
# Compliance register

This list shows each law or agency that touches Byahe365, what it asks of us, and what we do.
It is a working checklist written by Claude. It is **not legal advice**. A Philippine lawyer must review it, and the documents in this folder, before the public launch.

DPO: **Sherwin** ([[01 Decisions]] D31). NTC and NPC papers are in process (Sherwin, Dec 2026: registrations were paused recently).

## Philippine government
| Agency | Law / rule | What it means for Byahe365 | Our action | Status |
|---|---|---|---|---|
| **NPC** | RA 10173 Data Privacy Act + IRR | We collect names, phones, addresses, GPS, chat, and **ID images (sensitive)**. We must have a lawful basis, tell users, keep data safe, and honor data-subject rights. | [[02 Privacy Policy]], [[08 Privacy Manual]], [[09 Consent and notice texts]], [[Security plan]] | Drafted |
| NPC | Circular 2022-04 (registration) | Registration is required if we process sensitive data of ≥1,000 people (we will, via rider/merchant KYC). Register the DPO and each data processing system; new systems within 20 days; renew yearly. | Register DPO + "Byahe365 apps" system when NPC reopens. Keep proof of the attempt while paused. | In process |
| NPC | Circular 16-03 (breach) | Notify NPC and affected people **within 72 hours** of a serious breach. | Breach plan in [[08 Privacy Manual]] §6 | Drafted |
| **DTI** | RA 11967 Internet Transactions Act + IRR | Byahe365 is an **e-marketplace**. We must verify merchants (name, ID or business registration, address, contacts), make merchants show name, price, description; keep records; follow takedown orders; register with the E-Commerce Bureau / Online Business Database. | Merchant KYC fields, listing rules in [[04 Merchant Agreement]]; register on the OBD | To do |
| DTI | RA 7394 Consumer Act | Fair prices shown, no misleading ads, complaint handling, refunds for defective goods. | [[06 Cancellation, Refund and Deposit Policy]], support tickets (D29) | Drafted |
| DTI / SEC | Business registration | Business name (DTI) or corporation (SEC) for the operator. | Fill `[COMPANY LEGAL NAME]` in all documents | Sherwin |
| **NTC** | SMS rules, sender ID | OTP via Semaphore. Sender name must be registered with the telcos. Marketing SMS only with opt-in and a stop option. | Register `BYAHE365` in Semaphore; no promo SMS without consent | To do |
| NTC | VoIP rules (MC 05-08-2005) | VoIP sold as a service is regulated as a value-added service. Our in-app call is **free, app-to-app, tied to an order, no phone network**. | Lawyer to confirm no VAS registration is needed. Keep calls in-app only. | Ask lawyer |
| NTC | RA 11934 SIM Registration | Telcos register SIMs; not our duty. Helps traceability of OTP numbers. | None | — |
| **DICT** | RA 10175 Cybercrime Prevention Act | Cooperate with lawful orders; preserve data when ordered; no illegal content. | Data-preservation steps in [[08 Privacy Manual]] §8 | Drafted |
| DICT | National Cybersecurity Plan; RA 11930 (anti-OSAEC) | Platforms with user content must act on child abuse material and report it. | Image chat moderation + report flow ([[05 Community Rules]]) | Drafted |
| **DICT / DTI / DOST** | RA 11337 Innovative Startup Act | **Optional**: register as a startup for incentives, grants, and fast permits. | Consider after business registration | Optional |
| **DOST** | Startup grants (e.g., DOST-TAPI, Startup Grant Fund) | **Optional** funding; no duty. | Optional | Optional |
| BIR | NIRC, RA 11976 (EOPT) | Register; issue invoices for our fees (delivery/service fee). Merchants issue their own invoices for food. Check whether e-marketplace withholding rules apply (we do not hold merchant money in cash-only MVP). | Accountant review | Ask accountant |
| LGU Calapan | Business / Mayor's permit | Needed to operate. | Sherwin | To do |
| DOLE | Labor rules for delivery riders (DOLE labor advisory on delivery riders) | Riders are independent partners, not employees, but have rights to safety, fair pay info, and due process before deactivation. | [[03 Rider Partner Agreement]] | Drafted |
| LTO | RA 4136, RA 10054 (helmet), RA 11235 (motorcycle plates) | Riders need a valid licence, registered motorcycle (OR/CR), helmet. | Rider KYC + yearly re-check | Drafted |
| DSWD / NCDA | RA 9994 (seniors), RA 10754 (PWD) | 20% discount + VAT rules on food may apply to delivered meals. | Lawyer to confirm how this applies to online food orders; merchant handles the discount at their store | Ask lawyer |
| PCW / Safe Spaces | RA 11313 Safe Spaces Act | Online gender-based harassment is a violation; platforms should have a reporting process. | Report + block in chat; [[05 Community Rules]] | Drafted |
| LGU / FDA | Sanitary permits, food safety | Merchant duty. | Merchant warrants in [[04 Merchant Agreement]] | Drafted |

## International and app store rules
| Rule | What it means | Our action |
|---|---|---|
| EU GDPR / UK GDPR | Applies if we offer the service to people in the EU/UK (for example foreign tourists). | Same rights for all users (access, delete, export); lawful-basis table in the privacy policy |
| US COPPA and similar child laws | No accounts for children. | Users must be **18+** (Filipino law: minors cannot fully contract). Age check at sign-up. |
| Apple App Store Review Guidelines | User content needs filter, **report, block**, and contact info; in-app account deletion; privacy "nutrition label". | Block + report in chat (D23); delete account in Profile |
| Google Play policies | Data safety form, account deletion (in app + web link), background location rules, user data policy. | Background GPS only in Partner app during delivery (D19); web delete page |
| WCAG 2.2 AA | Accessibility good practice. | [[UI and UX standards]] |

## Before public launch
1. Lawyer review of all 60 Legal documents.
2. Fill every `[PLACEHOLDER]`.
3. Publish the Terms, Privacy Policy, Community Rules and Refund Policy at `byahe365.com/legal/...` and link them in both apps and the store listings.
4. NPC registration (or proof of filing), DTI OBD registration, BIR and Mayor's permit.
