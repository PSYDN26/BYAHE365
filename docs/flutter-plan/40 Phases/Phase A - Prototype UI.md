---
tags: [phase]
phase: A
updated: 2026-12-19
---
# Phase A — Prototype UI

## Goal
Clickable screens for every MVP Must, with sample data. No backend.

## Links
- Preview (main, teal): https://claude.ai/artifact/2vqv7qK9V7vGRscTzhNCsF
- Older green preview: https://claude.ai/artifact/NRHLN4mh6vi8f4Fi13XDeM
- Source: project file `byahe365-prototype/byahe365_prototype_src.zip` (Flutter 3.50.3).

## Tasks
| # | Task | Status |
|---|---|---|
| A1 | Theme: brand green, orange, cream, Plus Jakarta Sans, logo | Done |
| A2 | Customer: login, home, food, restaurant, checkout (cash), road route + fee | Done |
| A3 | Customer: tracking on hex map, push look-alike, inbox, orders | Done |
| A4 | Customer: profile, KYC, addresses (PSGC), delete account | Done |
| A5 | Rider: location notice, online switch, new-order alert, pool | Done |
| A6 | Rider: route confirm, hex tracking, off-route warning, cash collect, history | Done |
| A7 | Merchant web: new-order alert, order board, menu, restaurant, dashboard | Done |
| A8 | Admin web: dashboard, live hex map, late alert, KYC, applications, riders, permissions | Done |
| A9 | Sherwin review and change lists (Dec 17–19): 1:1 React rebuild, scope cut, teal look, chat/calls, item not available, uploads, merchant modes and deposits | Done |

**Version to use for implementation (Sherwin, 2026-12-19): the latest cloud prototype** — teal preview version `1797610706-7930`, source `byahe365-prototype/byahe365_prototype_src.zip`. On merge it replaces the PC branch's prototype in `apps/prototype`.

Status: **done.** The prototype is the visual spec for Phases 0–6. It is not production code ([[Code standards]]).

## Not in the prototype
Real map tiles (sample map only), real OSRM routes, real H3 index, backend calls, sound files.
