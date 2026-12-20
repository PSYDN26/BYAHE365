# Supabase

This directory holds the local configuration for your Supabase project, along with the migrations, functions, and seed data you add over time. Commit it to version control, but leave out local CLI state such as `.temp/` and any file with secrets, like `functions/.env`.

Run `supabase --help` to see what the CLI can do, or read the [local development guide](https://supabase.com/docs/guides/local-development).

[Supabase](https://supabase.com) is an open source Postgres development platform.

## Staging bootstrap — 2026-12-20

Project: `byahe365-staging` (`jpvzoqzzxdulxlvomofe`). Only staging was changed. The existing nine migrations were applied in order from MVP commit `8f4e00a9bdc2a16f6522029a90b3ac3c53f24416` via the Supabase management integration. The remote migration ledger generated new timestamps; the SQL was not modified. **Do not replay these migrations or reset the staging database.** Reconcile the CLI migration history using the documented migration repair workflow after reviewing this mapping and before a future `supabase db push`.

| Repository migration | Applied staging version |
| --- | --- |
| `20261219000100_extensions_and_schemas.sql` | `20261220110417` |
| `20261219000200_core_profiles.sql` | `20261220110424` |
| `20261219000300_core_idempotency.sql` | `20261220110428` |
| `20261219000400_core_auth_hook_and_audit.sql` | `20261220110433` |
| `20261219000500_core_otp_limits.sql` | `20261220110437` |
| `20261219000600_core_psgc_and_addresses.sql` | `20261220110441` |
| `20261219000610_psgc_oriental_mindoro.sql` | `20261220110447` |
| `20261219000700_core_kyc.sql` | `20261220110452` |
| `20261219000800_core_fees_and_quotes.sql` | `20261220110458` |

Verified on staging: 11 core tables have RLS, 443 PSGC records, 3 fare configurations, 1 service area, and the private KYC bucket. A read-only example `compute_fee('express', 3500, 'medium')` returned 8700 centavos (prototype fare configuration, not approved production pricing).

`account-delete` is deployed with JWT verification. `sms-send` and `quote-create` are not deployed yet, pending authorization and provider configuration for their external destinations. Before functional app testing, expose only the required `core` schema in staging Data API settings, keep existing least-privilege grants and RLS, enable the custom access-token hook, and configure the Semaphore and routing secrets in the Supabase dashboard. Do not commit secret or service-role keys. Review the default platform `public.rls_auto_enable()` advisor warning before broader access; the intentional service-role-only tables have RLS with no client policies. Test accounts and OTPs must be staging-only.
