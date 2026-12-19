# Personal data breach response plan (DRAFT — for lawyer review)

Based on RA 10173 and NPC rules on breach management. Owner: **DPO (Sherwin)**.

## Team
| Role | Person |
|---|---|
| DPO / lead | Sherwin |
| Technical lead | Claude-assisted engineering (Sherwin approves actions) |
| Legal counsel | `[LAWYER NAME]` |

## Steps and times
| # | Step | Time limit |
|---|---|---|
| 1 | **Detect and log**: alert, user report or staff finding. Open an incident record (time, what, who found it). | At once |
| 2 | **Contain**: revoke keys/sessions, turn off the feature flag, block the IP, take affected storage private. | Within 1 hour |
| 3 | **Assess**: what data, how many people, is sensitive personal information involved, risk of serious harm (identity fraud, safety). | Within 24 hours |
| 4 | **Notify the NPC** when the breach involves sensitive personal information or data that can enable identity fraud, and there is a real risk of serious harm. | **Within 72 hours** of knowing |
| 5 | **Notify affected users**: what happened, what data, what we did, what they should do, DPO contact. | Within 72 hours (unless NPC allows a delay) |
| 6 | **Fix** the cause and test the fix. | As fast as possible |
| 7 | **Report**: full report to the NPC if required; internal lessons learned. Keep records for 5 years. | Per NPC rules |
| 8 | Report cybercrime to **DICT CERT-PH** / PNP-ACG when a crime is involved. | When applicable |

## Annual
- Run one breach drill per year.
- Submit any annual security incident report the NPC requires.
- Review this plan when the system changes.
