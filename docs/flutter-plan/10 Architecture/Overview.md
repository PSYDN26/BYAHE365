---
tags: [architecture]
---
# Overview

## The parts
- **Mobile app** — Flutter for Android and iOS. See [[Customer app]], [[Rider app]], [[Organizer scanner]].
- **Web app** — Flutter Web. See [[Admin portal]], [[Merchant portal]], [[Organizer portal]].
- **Shared package** — one Dart package used by both apps. It has the models, API clients, login and theme.
- **Backends** — the current Supabase projects. We keep them. See [[Backend changes]].

```
Mobile app ─┐                    ┌─ Core API (login, KYC, roles, addresses, notifications)
            ├─ shared package ───┼─ Food API (restaurants, orders, riders)
Web app ────┘                    └─ Tickets API (events, bookings)
```

## Rules
- The apps do not talk to the database directly. They call edge functions only.
- The Core API gives the JWT. Food and Tickets check the same JWT.
- Each API has its own base URL in the app config. See [[Folder structure]].
- Use the same order statuses as today. Do not rename them.

## Why Flutter Web for the web app
- One language and one shared package for both apps.
- Admin and merchant screens are forms and tables. Flutter Web does this well.
- Risk: Flutter Web is heavy on the first load. This is OK for staff tools.
