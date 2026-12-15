# V3 Presentation — Calapan Smart Tourism Deck
## Phased Implementation Plan

> **Goal:** Build a third presentation deck ("V3 · Calapan Smart Tourism") alongside the existing V1 (Tech Deck) and V2 (Investor Story). This deck targets a government/LGU audience with an Apple-keynote aesthetic — 80–90% visuals, minimal text, full-bleed photography, glassmorphism, and subtle animations.
>
> **Workflow:** Each phase is self-contained. After completing a phase, I will stop and wait for your approval before starting the next one.

---

## Design System (applies to all phases)

| Token | Value |
|-------|-------|
| Heading font | Poppins Bold (system fallback: sans-serif) |
| Body font | Inter Medium (system fallback: sans-serif) |
| Primary | Navy `#1e3a5f` |
| Secondary | Emerald `#0F5C4D` |
| Accent | Gold `#eab308` |
| Surface | White `#ffffff` |
| Background gradient | Navy → deep emerald |
| Card style | Glassmorphism (frosted, translucent, soft shadow) |
| Icons | Lucide outline, rounded, consistent stroke |
| Animation | Fade, Scale, Parallax, Float — no flashy effects |
| Aspect | 16:9, responsive for desktop and tablet |

---

## Phase 1 — Data Model & Type System

**Deliverables:**
- Create `src/lib/presentationDataV3.ts`
- Define `TourismSlide` interface with fields: `id`, `kind`, `title`, `subtitle`, `keywords`, `visuals` (descriptions), `notes`, `icon`
- Define 10 slide kind types matching the plan: `opportunity`, `challenge`, `explore`, `ticketing`, `explorer_pass`, `ecosystem`, `community`, `analytics`, `economic_impact`, `closing`
- Export `TOURISM_SLIDES: TourismSlide[]` with all 10 slides' content, speaker notes, and visual descriptions
- Export V3 color/font constants (`V3_THEME`)

**Approval gate:** Review the slide content and structure before any visuals are built.

---

## Phase 2 — Reusable Visual Components

**Deliverables:**
- Create `src/admin/tourism/` directory for V3 components
- `GradientBackground.tsx` — Navy→emerald gradient with optional ambient glow orbs
- `GlassCard.tsx` — Frosted translucent card with soft shadow, rounded corners
- `HeroImage.tsx` — Full-bleed image container with gradient overlay and lazy loading
- `IconBadge.tsx` — Rounded icon container with consistent sizing and color theming
- `PhoneMockup.tsx` — Centered phone frame for app showcase slides
- `IconOrbit.tsx` — Orbiting icon arrangement around a central element
- `MetricCard.tsx` — Large number + label stat card
- `QRCard.tsx` — Stylized QR ticket card with scan animation hint

**Approval gate:** Review component styling and reusability before building slides.

---

## Phase 3 — Slides 1–3 (Opening Trio)

**Deliverables:**
- Create `src/admin/TourismSlideRenderer.tsx` — the main V3 slide renderer that routes by `kind`
- Slide 1 — **The Opportunity**: Hero aerial photo of Calapan, ferry route overlays, animated visitor flow, "Thousands Pass Through / Few Stay"
- Slide 2 — **The Challenge**: Split comparison (Current vs Opportunity), icons for paper tickets, queues, manual validation, lost spending
- Slide 3 — **Explore Calapan**: Phone mockup centered, orbiting icons (Food, Hotels, Events, Transport, Attractions)
- Each slide uses `GradientBackground`, `GlassCard`, and appropriate components from Phase 2
- Subtle fade-in animations on mount

**Approval gate:** Review the first three slides visually before continuing.

---

## Phase 4 — Slides 4–6 (Core Features)

**Deliverables:**
- Slide 4 — **Smart Ticketing**: Large QR ticket card, animated scan effect, benefits row (Fast / Secure / Paperless)
- Slide 5 — **Explorer Pass**: Premium digital pass design, voucher icons, price badge, glassmorphism
- Slide 6 — **Digital Tourism Ecosystem**: Radial ecosystem diagram — center: Byahe365, orbiting: Hotels, Restaurants, Transport, Museums, Guides, Resorts

**Approval gate:** Review slides 4–6 visually before continuing.

---

## Phase 5 — Slides 7–10 (Impact & Closing)

**Deliverables:**
- Slide 7 — **Community Tourism**: Photo collage layout, keywords (Discover / Experience / Support Local)
- Slide 8 — **Tourism Analytics**: Dark dashboard UI mockup with charts, heatmaps, visitor insights
- Slide 9 — **Economic Impact**: Circular journey diagram (Visit → Explore → Eat → Ride → Shop → Stay → Spend)
- Slide 10 — **Closing Vision**: Sunset hero image, campaign text (Explore Calapan / Eat Local / Ride Local / Shop Local / Stay Local)

**Approval gate:** Review the final four slides. All 10 slides should be renderable at this point.

---

## Phase 6 — Integration into Presentation Page

**Deliverables:**
- Add `deckVersion` state option `"v3"` alongside `"v1"` and `"v2"`
- Add "V3 · Calapan Tourism" toggle button in the top bar (Gold accent)
- Route `SlideRenderer` to `TourismSlideRenderer` when `deckVersion === "v3"`
- Update subtitle text to show "Calapan Smart Tourism Deck"
- Wire `slides` array to `TOURISM_SLIDES` when V3 is active
- Ensure keyboard navigation, fullscreen, notes, outline, and thumbnails all work with V3
- Build and verify no regressions in V1 or V2

**Approval gate:** Confirm V3 is accessible and navigable in the admin presentation page.

---

## Phase 7 — Offline Download Support

**Deliverables:**
- Extend `downloadOfflineDeck.ts` (or create a V3-specific `downloadOfflineTourismDeck.ts`) to generate a self-contained HTML file for the V3 deck
- Same offline features as V2: keyboard navigation, fullscreen, print/PDF, speaker notes
- Use system fonts only (no internet dependency) — Poppins/Inter loaded via Google Fonts `<link>` with system fallbacks so it degrades gracefully offline
- Add "Download Offline" button to the top bar when V3 is active

**Approval gate:** Download and test the offline HTML file.

---

## Phase 8 — Polish & Verification

**Deliverables:**
- Add CSS transition animations (fade, scale) between slides
- Verify responsive layout at desktop (16:9) and tablet sizes
- Ensure color contrast meets WCAG AA on all slides
- Run `npm run build` and fix any issues
- Final visual review of all 10 slides in fullscreen presentation mode
- Verify offline download works end-to-end

**Approval gate:** Final sign-off on the complete V3 deck.

---

## Notes

- **No Framer Motion installation** unless you approve it — animations will use CSS transitions and React state to keep the bundle small. If you want Framer Motion, say so during Phase 2 approval.
- **Images:** Slide visuals will use a mix of AI-generated images (for hero photos) and CSS-rendered graphics (for diagrams, QR cards, dashboards). Real Calapan photos can be swapped in later.
- **Each phase builds on the previous one** — no phase is skipped.
- **You can request changes at any approval gate** — I will not proceed until you are satisfied with the current phase.
