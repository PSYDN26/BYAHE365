---
tags: [architecture]
---
# Folder structure

One Git repo. Use Dart pub workspaces (or Melos).

```
byahe365/
├── apps/
│   ├── mobile/                 # Flutter app: customer, rider, organizer scanner
│   │   └── lib/
│   │       ├── main.dart
│   │       ├── router.dart     # go_router, routes by role
│   │       └── features/
│   │           ├── auth/
│   │           ├── home/
│   │           ├── food/       # browse, cart, checkout, tracking
│   │           ├── tickets/    # browse, buy, my tickets, QR
│   │           ├── rider/      # online, pool, delivery, history
│   │           ├── scanner/    # organizer scanner
│   │           ├── notifications/
│   │           └── profile/    # profile, KYC, addresses
│   └── web/                    # Flutter Web: admin, merchant, organizer
│       └── lib/
│           ├── main.dart
│           ├── router.dart
│           └── features/
│               ├── auth/
│               ├── admin/
│               ├── merchant/
│               └── organizer/
├── packages/
│   ├── byahe_core/             # models, API clients, auth, storage
│   │   └── lib/
│   │       ├── api/            # core_api.dart, food_api.dart, tickets_api.dart
│   │       ├── models/
│   │       ├── auth/
│   │       └── config/         # base URLs per environment
│   └── byahe_ui/               # theme, colors, buttons, address picker, map widget
├── supabase/                   # copied from the Bolt project
└── docs/                       # this vault
```

## Rules
- A screen never calls `http` directly. It calls a client in `byahe_core/api`.
- One folder for each feature. Each feature has `data/`, `state/` and `screens/`.
- Put secrets in `--dart-define` or `.env` files that Git ignores.
