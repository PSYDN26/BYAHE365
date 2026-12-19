---
tags: [architecture]
updated: 2026-12-19
---
# Folder structure

One Git repo (`PSYDN26/BYAHE365`). Dart pub workspace. This is the only layout; other notes link here.

```
byahe365/
├── apps/
│   ├── customer/          # Byahe365 app (Android, iOS)
│   ├── partner/           # Byahe365 Partner app (rider)
│   ├── web/               # Partners web: merchant, admin, CSR
│   └── prototype/         # clickable prototype (reference only, not shipped)
├── packages/
│   ├── byahe_core/        # models, API client, auth, errors, idempotency, config, remote config
│   ├── byahe_ui/          # design system: tokens, theme, ActionButton, cards, forms, states
│   ├── byahe_maps/        # map, H3, route line, tracking widgets
│   ├── feature_orders/    # cart, checkout, order status, tracking
│   ├── feature_chat/      # chat, hand-off phases, calls (WebRTC), report/block
│   ├── feature_menu/      # stores, menus, categories, items
│   └── feature_deposit/   # deposit request, proof, confirm
├── supabase/
│   ├── migrations/        # SQL, numbered, one change each
│   ├── functions/         # Edge Functions (TypeScript)
│   ├── tests/             # pgTAP (RLS, SQL functions)
│   └── seed.sql           # test data (local and staging only)
├── infra/
│   └── routing/           # Docker: OSRM profiles, Caddy
├── env/                   # dev.json, staging.json, prod.json (no secrets)
├── .github/workflows/     # CI
└── docs/
    ├── flutter-plan/      # this vault
    └── legal/             # copy of 60 Legal for the website
```

## Inside each app or feature package
```
lib/src/<feature>/
  presentation/   screens, widgets, controllers (Riverpod)
  application/    use cases
  domain/         entities, value objects, rules (pure Dart)
  data/           repositories, DTOs, API calls
```
Layer rules: [[Code standards]] §2.

## Rules
- A screen never calls HTTP directly. It calls a controller → use case → repository.
- Secrets never go in `env/*.json` or Git. They live in GitHub and Supabase secrets.
- The prototype stays in `apps/prototype` as the visual reference until the real screens match it.
