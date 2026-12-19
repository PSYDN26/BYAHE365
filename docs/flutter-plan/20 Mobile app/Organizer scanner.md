---
tags: [mobile, organizer]
role: event_organizer
---
# Organizer scanner

> **Later — not in this sprint** ([[01 Decisions]] D11). When tickets start, the scanner goes in the Partner app.

Role: `event_organizer`. App: mobile. Decision: [[01 Decisions]] D8.

The organizer manages events on the web ([[Organizer portal]]). The phone is only for the door.

## Screens
| Screen | What it does |
|---|---|
| My events today | List of the organizer's events for today and tomorrow. |
| Scanner | Camera scans the QR. Calls `ticket-validate`. |
| Result | Big green "VALID", or big red "USED" / "NOT VALID", with name and ticket type. Sound and vibration. |
| Count | Checked-in count against tickets sold. |

## Rules
- Each QR works once.
- Show the result for 2 seconds. Then go back to the camera.
- If there is no internet, show a clear error. Offline scan is not in the MVP.
