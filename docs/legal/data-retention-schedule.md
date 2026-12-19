# Data retention schedule (DRAFT — for lawyer review)

Rule: keep data only as long as the purpose needs it or the law requires. A daily job deletes or anonymizes expired data.

| Data | Keep for | Then | Reason |
|---|---|---|---|
| Rider GPS points (raw) | 90 days after the order | Delete; keep only H3 cells and km | Disputes about routes |
| Chat messages | 1 year after the order | Delete | Safety reports, disputes |
| Chat attached to an open report/ticket | Until closed + 1 year | Delete | Legal claims |
| Call logs (no audio) | 1 year | Delete | Safety |
| Proof of deposit images | 1 year after the order | Delete | Refund tickets |
| Orders and invoices (amounts, dates) | As required by tax law (counsel to confirm, typically 10 years for BIR books) | Anonymize customer identity when possible | Tax |
| Account profile | While active | Delete within 30 days of account deletion | Contract |
| KYC documents (riders, merchants) | While active + `[period counsel confirms]` | Delete | Legal obligation, disputes |
| SMS log (masked number, status) | 6 months | Delete | Fraud monitoring |
| Server/app logs (masked) | 30 days | Delete | Security |
| Admin audit log | 5 years | Delete | Accountability |
| Backups | 30 days rolling (point-in-time) | Overwritten | Recovery |
| Marketing consent records | While consent is active + 3 years | Delete | Proof of consent |
