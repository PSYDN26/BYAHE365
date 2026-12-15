---
tags: [architecture, auth]
---
# Accounts and roles

Decision: [[01 Decisions]] D4 — one role for each account.

## What changes from today
- Today one account can have many roles. The user switches persona.
- New rule: one account has **exactly one** role.
- The persona switch is removed from the apps.

## How a user gets a role
1. A user signs up in the mobile app. The role is `customer`.
2. A rider, merchant or organizer applies with a **new** account (new email or phone).
3. An admin approves the application. The account changes from "applicant" to the new role.
4. Admin accounts are made by a super admin only.

## Backend work
See [[Backend changes]] items B1 and B2.

## In the apps
- After login, read the role from the JWT.
- Send the user to the home screen for that role.
- If the role does not belong in this app, show a message and log out.

## Existing users with many roles
- Open question. See [[Open questions]] Q1.
