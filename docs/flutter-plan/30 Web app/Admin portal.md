---
tags: [web, admin]
role: super_admin, admin_manager, admin_executive, csr
updated: 2026-12-19
---
# Admin portal (Partners web)

Roles: `super_admin`, `admin_manager`, `admin_executive`, `csr`. The permissions table decides which menu items each role sees. 2-step login required.

## Side menu and screens
| Group | Screen | What it does | Ref |
|---|---|---|---|
| Overview | Dashboard | Users, pending KYC, live orders, late orders | `admin/AdminDashboard` |
| Operations | Live orders | Active orders on the hex map; late orders in red; off-route flags | |
| Operations | Riders, Assignments | Status, cash on hand, manual (re)assign | |
| People | Users and KYC | Search, view KYC (signed links), approve/reject | |
| People | Applications | Rider and merchant applications (ITA merchant checks) | [[00 Compliance register]] |
| Merchants | Store categories | Manage the list (stores pick up to 3) | D26 |
| Merchants | Deposit QR | Approve / reject merchant deposit QR | D27 |
| Support | Support tickets | CSR queue, deposit disputes, refunds | D29 |
| Support | Chat reports | Reported messages/chats; warn, suspend, ban | D23 |
| Content | Homepage | Hero photos (upload, WebP), deals, featured food manual/automatic | D21 |
| Settings | Fare config | Base, per km, size add-ons; versioned | D22 |
| Settings | Remote config | Feature flags, minimum app version | [[Deployment and release]] |
| Settings | Permissions | Role and permission matrix (super admin only) | |
| Settings | Audit log | Every admin and money action | [[Security plan]] |

## Not moved
Pitch decks and the architecture explorer stay in the old React app.
