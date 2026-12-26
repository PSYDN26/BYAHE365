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

## Pending staging migrations — 2026-12-21

Not yet applied to staging. Apply in this order, only after `supabase migration list` shows the nine bootstrap rows repaired to the repository versions above:

| Repository migration | Purpose |
| --- | --- |
| `20261220193425_free_kyc_cod.sql` | Role-based KYC evidence, MFA reviewers, COD eligibility |
| `20261221001000_food_stores_menus.sql` | Stores, categories, menus, opening hours |
| `20261221002000_food_orders.sql` | Orders, `place_order` (refuses COD without approved KYC), rider pool |
| `20261221003000_food_media_store_setup.sql` | Guest browse, store setup, public `media` bucket, realtime |
| `20261221004000_food_order_chat.sql` | Order chat, deposit proof (private `chat` bucket), reports, blocks |
| `20261221005000_core_notifications.sql` | Device tokens, notification outbox, alert triggers |
| `20261221006000_admin.sql` | Staff levels, partner/store review, homepage manager, audit |
| `20261221007000_otp_guard_and_ops_alerts.sql` | OTP tickets (IP/device limits), whole-app OTP alert + stop, `core.ops_alerts` |

These were written as `20261219001000`–`001500` in the Dec 20 cloud build and renamed to sort after the KYC migration. The old per-document `admin_review_kyc` was removed: KYC decisions only go through `core.review_kyc_case` (MFA reviewer, exact evidence IDs, attestations). Partner activation through `admin_set_account_status` uses `core.kyc_approved_for`.
