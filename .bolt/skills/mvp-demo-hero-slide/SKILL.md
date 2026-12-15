---
name: mvp-demo-hero-slide
description: Build the MVP Demonstration Hero Slide (Slide 3) — a fully animated, auto-playing cinematic prototype inside a smartphone frame showing one complete customer journey through the actual application. Use whenever the user asks to build, create, or generate the MVP demo slide, Slide 3, the hero slide, the animated prototype, the product demo, or the INNOSTAGE demonstration. Trigger on any mention of "MVP demo", "hero slide", "animated prototype", "Slide 3", or "product video".
---

# MVP Demonstration Hero Slide (Slide 3)

## Overview

This is the centerpiece of the presentation. It is NOT a slide with screenshots, NOT a slideshow, and NOT a mockup. It is an animated prototype built from the ACTUAL UI components, screens, layouts, colors, icons, typography, and interactions from the existing application.

## Data Source

Use the existing application. Do NOT redesign, fake, or simplify the UI. Use the exact screens already built inside the project. Populate with realistic sample data:

- Sample Consumer: Maria Santos
- Sample Merchants: Mang Inasal Calapan, Jollibee Calapan, Oriental Café
- Sample Rider: Juan Dela Cruz
- Sample Address: Calapan City
- Use realistic food images already available in the project

## Demonstration Story

Animate one complete customer journey:

Launch App → Landing Page → Search Merchant → Merchant Results → Open Merchant → Browse Menu → Select Food → Add to Cart → Review Cart → Checkout → Select Payment → Place Order → Order Confirmation → Merchant Receives Order → Merchant Accepts → Preparing Food → Assign Rider → Rider Accepts → Map Tracking → Rider Near Destination → Food Delivered → Customer Receives Order → Rate Experience

## Timing

Total: 25–30 seconds, auto-advancing.

| Phase | Duration |
|---|---|
| Launch | 2s |
| Browse Merchant | 4s |
| Browse Menu | 4s |
| Add to Cart | 3s |
| Checkout | 4s |
| Merchant Accept | 2s |
| Assign Rider | 3s |
| Track Rider | 5s |
| Delivered | 3s |

## Animation Style

Every transition mimics a real mobile app. Use: screen slide, button press, ripple click, loading spinner, progress indicator, map movement, location pin movement, notification toast, bottom sheet, card expansion, smooth scrolling, micro-interactions. Never instantly switch screens.

## Device Frame

Modern smartphone frame, centered and static. Only the application changes inside. Slow cinematic zooms and slight parallax allowed. Never rotate the phone or use dramatic camera effects.

## Supporting Graphics

Outside the phone, subtle floating labels only: Browse → Order → Track → Delivered. Do not clutter. The phone is the hero.

## Final Scene

The last frame displays "Delivered Successfully" and "Welcome to Byahe365." This transitions into Slide 4.

## Presenter Synchronization

The animation auto-advances. No clicking required. The presenter speaks while it plays.

## Implementation

Build as a React component using the project's actual UI styling (colors, fonts, icons, layout patterns). Use Tailwind CSS and inline styles matching the real screens. Use lucide-react icons. Use Pexels images for food photography. The component receives no props and auto-plays on mount with a replay button.
