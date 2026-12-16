---
tags: [phase]
phase: 0
---
# Phase 0 — Setup

## Goal
Make an empty repo that builds both apps.

## Tasks
1. Make the Git repo with the layout in [[Folder structure]].
2. Copy `supabase/` from the Bolt folder. Get the Tickets backend code (see [[Backend changes]] B9).
3. Make the Flutter apps `apps/mobile` and `apps/web`.
4. Make the packages `byahe_core` and `byahe_ui`.
5. Add the packages in [[Packages]]. Check the newest versions.
6. Make a Firebase project. Add Android, iOS and web apps.
7. Add the theme (colors, fonts, logo) to `byahe_ui`.
8. Set up CI: analyze, test and build on each push. Build both the Android APK and the iOS IPA (iOS needs a macOS runner and an Apple developer account).
9. Set up the web app domain on Cloudflare (for example `partners.byahe365.com`).

## Done when
- Both apps run and show a blank home screen.
- CI is green.
