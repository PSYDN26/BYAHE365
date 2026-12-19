---
tags: [web, organizer]
role: event_organizer
---
# Organizer portal

> **Later — not in this sprint** ([[01 Decisions]] D11). When tickets start, the scanner goes in the Partner app.

Role: `event_organizer`. App: web. The door scanner is in the mobile app: [[Organizer scanner]].

## Side menu and screens
| Screen | What it does | Old React file |
|---|---|---|
| Dashboard | Upcoming events, tickets sold. | `organizer/OrganizerDashboard.tsx` |
| Events | List. Create. Edit. Publish. Cancel. | `organizer/OrganizerEventsPage.tsx`, `OrganizerEventEditorPage.tsx` |
| Ticket types | Name, price, capacity. | `organizer/OrganizerTicketTypesPage.tsx` |
| Bookings | All bookings. Search. Filter by status. | `organizer/OrganizerBookingsPage.tsx`, `OrganizerEventBookingsPage.tsx` |
