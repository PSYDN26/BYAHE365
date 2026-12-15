<!-- Upon reading this file: open session_plan_subapp.md and verify it reflects any Gateway changes made so far, then update it before proceeding. -->

# Byahe365 Gateway — Phase 1: Core Identity & Single Active Session
## Implementation Plan

---

## Objectives

- Gateway remains the ONLY login point, JWT issuer, and session manager.
- Business modules remain stateless — they only verify JWT signatures.
- A user may only have ONE active session at any time.
- Future modules require zero authentication redesign.

---

## Phase 1 — Database Foundation

**File:** `supabase/migrations/20260626000001_create_user_sessions.sql`

Creates `user_sessions` table with full device-aware schema.

Columns:
- id (uuid, PK)
- user_id (uuid, FK → users.id, CASCADE DELETE)
- session_id (uuid, UNIQUE NOT NULL)
- device_name (text, nullable)
- device_type (text, nullable — mobile/desktop/tablet)
- browser (text, nullable)
- platform (text, nullable)
- ip_address (text, nullable)
- user_agent (text, nullable)
- login_at (timestamptz, NOT NULL, default now())
- last_seen_at (timestamptz, NOT NULL, default now())
- expires_at (timestamptz, NOT NULL)
- is_active (boolean, NOT NULL, default true)
- revoked_at (timestamptz, nullable)

Indexes:
- idx_user_sessions_user_id
- idx_user_sessions_session_id
- idx_user_sessions_active (user_id, is_active)

RLS: Enabled. Service role only — no direct client access.

---

## Phase 2 — Shared Internal Modules

Directory: `supabase/functions/_shared/`

**cors.ts** — `corsHeaders` object + `handleCors(req)` helper
**responses.ts** — `ok(data, status?)` and `err(message, status)` helpers
**errors.ts** — Typed error constants (UNAUTHORIZED, SESSION_INVALID, etc.)
**logger.ts** — Structured `log(level, message, context?)` helper
**auth.ts** — THE ONLY JWT verification implementation in the codebase
  - `JwtPayload` interface (sub, sid, byahe_id, email, name, roles, iss, iat, exp)
  - `verifyJwt(token, secret)` — verifies signature, exp, iss, required claims including sid
  - `requireAuth(req, supabase, secret)` — extracts token, verifies JWT, validates session in user_sessions, updates last_seen_at
  - `checkPermission(supabase, roles, permission)` — RBAC helper
  - `logAudit(supabase, entry)` — audit log helper
  - `AuthError` class — typed error with status and code

---

## Phase 3 — Auth Edge Functions

### auth-login
- Deactivate all previous sessions for user
- Generate UUID session_id
- Insert new row into user_sessions (with device/IP metadata from request headers)
- Embed `sid` claim in JWT
- Remove any logic that does not serve these goals

### auth-register
- Same session creation logic as auth-login after user creation
- Embed `sid` in JWT

### auth-refresh
- Use `requireAuth` to validate current session is still active
- Preserve same `sid` in new JWT — refresh does NOT create a new session
- REMOVED: 30-day grace period on expired tokens

### auth-me
- Replace inline verifyJwt with `requireAuth` from _shared/auth.ts
- Session validation happens inside requireAuth

### auth-logout (NEW)
- Call `requireAuth` to get payload
- Deactivate session: UPDATE user_sessions SET is_active = false, revoked_at = now() WHERE session_id = payload.sid
- Return 200 OK
- Log audit: action = "user.logout"

---

## Phase 4 — All Other Core Edge Functions

All functions updated to remove inline JWT code and use `requireAuth` from `../_shared/auth.ts`.

Functions updated:
- admin-applications
- admin-audit-log
- admin-kyc-review
- admin-org-members
- admin-organization-detail
- admin-organizations
- admin-permissions
- admin-review-application
- admin-stats
- admin-users
- assign-role
- kyc-submit
- kyc-upload
- partner-apply
- user-sync

Deleted from each: `corsHeaders`, `base64urlDecode`, `verifyJwt`, `checkPermission`, `logAudit` (all now in _shared).

---

## Phase 5 — Frontend Changes

**src/lib/auth.ts**
- No separate session_id storage. The `sid` lives inside the JWT only.
- Add `getSessionId()` — decodes JWT and returns `payload.sid` (read from token, never stored separately).

**src/lib/api.ts**
- In the 401 handler: parse response body, check if `data.error === "Another session is active"`, redirect to `/login?reason=session`.
- Add `logout()` export — POST to `auth-logout` (best-effort).

**src/lib/foodApi.ts**
- Same 401 handler update — redirect to `/login?reason=session` on session mismatch.

**src/lib/ticketsApi.ts**
- Same 401 handler update.

**src/lib/AuthContext.tsx**
- `handleLogout()`: call `logout()` from api.ts before `clearToken()` (best-effort: try/catch, always clears local state).

**src/pages/LoginPage.tsx**
- On mount, read `?reason` from `window.location.search`.
- If `reason === "session"`, show amber warning banner: "Another session is active. You have been signed out."

**src/App.tsx**
- `AdminRoute`: keep role check AND require `activePersona` is an admin persona.
- `OrganizerRoute`: keep role check AND require `activePersona === "event_organizer"`.
- `MerchantRoute`: keep role check AND require `activePersona === "merchant"`.

---

## Deliverables Checklist

| Item | Status |
|---|---|
| Migration: user_sessions table | ✅ Completed |
| Shared module: _shared/cors.ts | ✅ Completed |
| Shared module: _shared/responses.ts | ✅ Completed |
| Shared module: _shared/errors.ts | ✅ Completed |
| Shared module: _shared/auth.ts | ✅ Completed |
| Shared module: _shared/logger.ts | ✅ Completed |
| auth-login: session creation + sid in JWT | ✅ Completed |
| auth-register: session creation + sid in JWT | ✅ Completed |
| auth-refresh: preserve sid, no new session | ✅ Completed |
| auth-me: use shared requireAuth | ✅ Completed |
| auth-logout: new function, deactivate session | ✅ Completed |
| All Core functions: use shared requireAuth | ✅ Completed |
| api.ts: session 401 differentiation | ✅ Completed |
| foodApi.ts: session 401 differentiation | ✅ Completed |
| ticketsApi.ts: session 401 differentiation | ✅ Completed |
| AuthContext: server logout call | ✅ Completed |
| LoginPage: session eviction message | ✅ Completed |
| App.tsx: persona-gated routes | ✅ Completed |

---

## Final Architecture Checklist

- [x] Gateway owns authentication
- [x] Gateway owns session management
- [x] JWT contains sid
- [x] One active session enforced
- [x] Shared JWT verifier implemented
- [x] No duplicated JWT verification
- [x] Business modules remain stateless
- [x] No authentication redesign required for future modules

---

## Breaking Changes

- JWT payload now contains `sid` claim. Any client holding an old JWT without `sid` will be rejected after deploy.
- All users will be logged out on first deploy. This is expected and acceptable.
- The 30-day refresh grace period is removed. Expired tokens are now truly expired.

---

## Rollback Strategy

- Rollback database: DROP TABLE user_sessions.
- Redeploy all edge functions from the previous state.
- Frontend localStorage tokens remain valid if rollback is fast (within 7-day expiry window).
- No data loss to user identity (users, profiles, roles are untouched).

---

## Security Improvements

- Server-side session invalidation replaces client-only logout.
- Single active session prevents credential sharing and account takeover persistence.
- Device metadata captured at login enables future security audit features.
- Expired tokens can no longer be refreshed (30-day grace removed).
- All JWT verification is centralized — no partial or inconsistent verification.
- `iss` claim is now validated on every request (was not before).
- `sid` claim presence is required — old tokens without it are rejected.
