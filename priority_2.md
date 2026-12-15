# Priority 2 — Optional Improvements (Post Phase 1)

These items are non-blocking. Phase 1 is fully shipped. Come back to these when capacity allows.

---

## 1. Sub-App Shared Auth Refactor

**What:** The Food and Tickets backends each contain duplicated `verifyJwt` / `base64urlDecode` code across all their edge functions. Neither does session validation — they only verify the HMAC signature.

**Why:** Code drift. If a JWT verification bug is found, it must be patched in 13+ places across two separate Supabase projects.

**Scope:**
- Create `supabase/food-backend/functions/_shared/auth.ts` — signature-only JWT verifier, no session check.
- Update all 13 Food edge functions to import from it.
- Create equivalent for Tickets backend when that codebase exists.
- Deploy each sub-app project separately (they are different Supabase instances).

**Files to update (Food):**
- restaurant-list, restaurant-detail, order-create, order-list, order-detail, order-cancel
- merchant-restaurant, merchant-setup, merchant-orders, merchant-order-status
- menu-category-save, menu-item-save, menu-item-toggle

**Note:** Sub-apps must NOT validate `sid` against `user_sessions` — that table belongs to the Gateway Core project and is not accessible from Food/Tickets Supabase instances.

---

## 2. Session Management UI

**What:** An "Active Sessions" tab in ProfilePage that shows a user's current and past sessions, with the ability to remotely revoke any active session.

**Requires:**
- New Gateway edge function: `GET user-sessions` — returns all `user_sessions` rows for the authenticated user (filtered by `is_active = true` or all, with pagination).
- New Gateway edge function: `POST user-sessions/revoke` — deactivates a specific session by its `session_id` (only if `user_id = payload.sub` to prevent IDOR).
- Frontend: Sessions tab in ProfilePage showing device_type, browser, ip_address, login_at, last_seen_at, with a "Sign out" button per row.

**Security note:** The revoke endpoint must verify `user_id = auth.uid()` — users can only revoke their own sessions. Admins revoking other users' sessions is a separate permission.

---

## 3. BYAHE_JWT_SECRET Rotation Runbook

**What:** A documented procedure for safely rotating the shared JWT secret across all three Supabase projects without extended downtime.

**Why:** The current secret is shared across Gateway Core, Food, and Tickets. If it is compromised, all three must be rotated in a coordinated window.

**Steps to operationalize:**
1. Agree on a maintenance window (all active sessions will be invalidated).
2. Generate new secret: `openssl rand -base64 48`.
3. Update `BYAHE_JWT_SECRET` in Gateway Core Supabase secrets first.
4. Immediately update Food Supabase secrets.
5. Immediately update Tickets Supabase secrets.
6. All edge functions pick up the new secret on next invocation (no redeploy needed for env-var-only changes).
7. All users will be logged out — this is expected and acceptable.
8. Monitor error rates for 15 minutes post-rotation.

**Future option:** Implement a dual-secret transition window (accept both old and new secret for 5 minutes) to achieve zero-downtime rotation. Not implemented yet.
