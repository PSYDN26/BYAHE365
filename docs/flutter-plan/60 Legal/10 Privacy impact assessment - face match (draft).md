# Privacy impact assessment: ID and face match (DRAFT)

Draft by Claude, 2026-12-30, for ticket B365-082 (decision D56). **Not signed and not legal advice.** The DPO and a Philippine lawyer must complete and sign it before real people use the face match. NPC Circular 2026-01 asks for an assessment before biometrics, facial recognition or automated decisions are used, and a review each year; the lawyer confirms the exact duties.

| Question | Answer |
|---|---|
| What we do | Compare the face on an ID with the face in a live selfie, one to one, and use the score to pass, send back, or ask staff |
| Why | Cash on delivery and riders at the door need known people. Law on internet transactions asks platforms to know their merchants |
| Whose data | Customers who order with cash, riders, store owners. 18 or older only |
| Data | ID photo, live selfie sheet (several pictures), score, light results, yes or no results, keyed code of the ID number. The face description (128 numbers) is made in memory and never stored |
| Lawful basis | Consent for sensitive personal information; contract; legal duty for merchants. **Lawyer to confirm** |
| Where | Our own Supabase project (Singapore). No AI company gets a picture. Cross-border terms: see 07 Data Processing Agreement |
| Who sees it | Staff who review identities, with an authenticator code. Each view and decision is in the audit log |
| How long | See the retention rules in 08 Privacy Manual (partner ID photos 1 year after the account closes) |

## Automated decisions

| Result | Rule now | Person involved |
|---|---|---|
| Pass | Score 0.50 or more and every other check good | Staff look later. Until then ₱500 per order and 1 open order |
| Staff | Everything between, or any doubt | Staff decide |
| Send back | Score under 0.25, or no face seen | The person can try again. After 3 in one day staff decide. Support can be asked at any time |

## Risks and what we do

| Risk | What we do | Still open |
|---|---|---|
| A wrong match passes a stranger | High score, live steps, screen color on the face, duplicate ID check, low cash limit, staff look later | Test on Philippine IDs and faces. Current numbers come from a small public photo set |
| A wrong "send back" for a real person (light, old ID photo, skin tone, age) | Low cut-off, tries limit, then a person. Reason in plain words | Measure results per group in the pilot |
| Photo, video or virtual camera | Random color order on the whole screen, read by the server on skin and eyes | Not a certified liveness test |
| A real-looking false ID | Not solved by a face match. Staff look, duplicate number check | Later: National ID eVerify |
| Light-sensitive people | One color a second, the step can be turned off | None |
| People who cannot or do not want to use it | Another way through support | Write the support steps |
| Leak of pictures | Private storage, reviewers only, no pictures in logs, retention job | Security test before launch |
| License of the model training photos | Written down in `supabase/DEPLOY.md` | Lawyer to confirm business use of SFace |

## To sign

| Role | Name | Date | Signature |
|---|---|---|---|
| Data Protection Officer | | | |
| Lawyer | | | |
