---
tags: [architecture, backend]
---
# Backend changes

We keep the Supabase backends. We add only what Flutter needs.

| # | Change | Project | Why |
|---|---|---|---|
| B1 | Allow only one role for each account. Block a second role on the same account. | Core | [[Accounts and roles]] |
| B2 | Change `partner-apply` so that a new account applies. Remove role switching. | Core | [[Accounts and roles]] |
| B3 | New table `device_tokens` (user, token, platform, app, updated_at). New function `device-token-save`. | Core | Push |
| B4 | Change `notify-user` to send FCM push and save to `notifications`. | Core | Push |
| B5 | Call `notify-user` from Food and Tickets on each status change. | Food, Tickets | Push |
| B6 | Make sure the JWT refresh works from a mobile app (no cookies). Store the refresh token in secure storage. | Core | Login |
| B7 | Add CORS for the new web app domain. | All | Web app |
| B8 | Remove payment fields from checkout or set them to `cash`. | Food, Tickets | [[01 Decisions]] D6 |
| B9 | Get the Tickets backend code into the repo. It is not in the Bolt folder today. | Tickets | We must change it |

## Do not change
- Order status names.
- Edge function names, unless a note says so.
- PSGC address tables.
