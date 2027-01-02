# Production setup checklist

Nothing here runs until Sherwin approves the production launch and pays for
the paid parts. Staging (`jpvzoqzzxdulxlvomofe`) is never touched by these steps.
Every production workflow run waits for Sherwin's approval (GitHub environment
"production" with Sherwin as required reviewer).

| # | Step | Who | Tool / check |
|---|------|-----|--------------|
| 1 | Make the production Supabase project (Pro plan, Singapore region) | Sherwin | Supabase dashboard |
| 2 | GitHub → Settings → Environments → new `production`; Required reviewers = Sherwin; add secrets `PROD_PROJECT_REF`, `PROD_ACCESS_TOKEN`, `PROD_DB_PASSWORD` | Sherwin | GitHub |
| 3 | Data API: expose schemas `core` and `food`; enable extensions as in `supabase/DEPLOY.md` §1 | Sherwin or Claude (dashboard) | `prod-db.yml` step `status` |
| 4 | Migrations: `dry-run`, read the list, then `push` with confirm `PRODUCTION` | Claude, Sherwin approves the run | `prod-db.yml` |
| 5 | Edge Function secrets (DEPLOY.md §3): ROUTING_*, TURNSTILE_SECRET_KEY, SEMAPHORE_*, SEND_SMS_HOOK_SECRET, CRON_SECRET, FIREBASE_SERVICE_ACCOUNT (the ID-number hash key is made by the migration in each database, so production gets its own) | Sherwin | Supabase dashboard |
| 6 | Functions: `functions`, then `functions-external` (real SMS) | Claude, Sherwin approves | `prod-db.yml` |
| 7 | Auth settings (DEPLOY.md §4): phone on, both hooks, TOTP, site URL = production web | Sherwin or Claude | `status` runs `tools/prod/check_auth.py`, must print "Auth settings ready" |
| 8 | Seed data: service areas, fare config, store categories. Reviewed values only, no test stores or people | Claude, Sherwin checks | SQL file reviewed in a PR |
| 9 | First super admin: staff set-up code (step `staff-invite` to add to `prod-db.yml` when needed) | Claude + Sherwin | |
| 10 | `env/prod.json`: production URL, publishable key, tile URL, Turnstile site key | Claude | `tools/prod/preflight.py` (release builds refuse prod until it passes) |
| 11 | Play upload key: secrets `ANDROID_UPLOAD_*` | Sherwin | release-builds refuses prod without them |
| 12 | Firebase for push (DEPLOY.md §6) | Sherwin | |
| 13 | Web: production Cloudflare Pages projects + domains (app., ops.) | Claude, Sherwin approves | web-deploy for prod (to add) |
| 14 | Legal pages public (Privacy, Terms, delete-account URL) | Sherwin + lawyer | Play listing needs the URLs |
| 15 | Release builds `stage=prod` → AAB to Play internal testing → closed test → production | Claude builds, Sherwin uploads | Only after ALL QA passes |

Never deploy `wipe-test-data` or `setup-test-data` to production. The wipe also refuses there: it runs only when the
Vault secret `project_url` is the staging project, so production must hold its own URL.

Rules: never `db reset` production, never replay migrations, never copy staging
users or KYC files into production, never print secrets in logs (the repo is public).
