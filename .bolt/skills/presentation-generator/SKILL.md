---
name: presentation-generator
description: Generate a complete competition-ready presentation directly from the application's system information, database schema, branding assets, and project documentation. Use whenever the user asks to create, build, or generate a presentation, pitch deck, slide deck, or pitch presentation — especially for startup pitch competitions, innovation challenges, investor presentations, LGU presentations, government funding (DOST, DTI, DICT), or university innovation competitions.
---

# Intelligent Pitch Presentation Generator

## Primary Objective

Whenever requested to create a presentation:

1. Read the application's structure.
2. Understand what the application does.
3. Analyze every feature.
4. Analyze branding.
5. Analyze screenshots.
6. Analyze logos.
7. Analyze UI.
8. Analyze project documentation.
9. Produce a professional presentation following the competition framework.

Never invent features. Never omit existing features. Always explain features in business language.

## Knowledge Sources

Before creating slides, automatically analyze:

### Branding
Look for `/logo`, `/assets/logo`, `/public/logo`, `/public/icons`. Extract logo, colors, icon style, typography, and branding language.

### UI Screens
Search for `/screenshots`, `/mockups`, `/design`, `/assets`. Collect dashboard, landing page, authentication, marketplace, booking, profile, admin, analytics, maps, payments, notifications, and settings screens. Use screenshots whenever possible. If unavailable, create image placeholders.

### System Documentation
Search README, `docs/`, architecture, database, api, features, planning, roadmap files. Extract purpose, mission, vision, core features, unique selling points, business model, technology, architecture, and roadmap.

### Source Code
Analyze pages, components, routes, database, and APIs. Extract actual implemented features. Do NOT assume unfinished features exist.

## Competition Framework

Generate slides following this order:

1. **Cover** — Logo, project name, tagline, competition, presenter, organization, date, hero illustration
2. **The Problem** — What problem exists, who experiences it, why it's important; support with statistics and research
3. **Current Situation** — Current workflow, pain points, existing solutions, weaknesses; journey diagram
4. **Solution** — What the application is, how it works, main modules, value proposition; system overview
5. **Features** — Group features by persona (Customer, Merchant, Driver, Admin, Partner, LGU); feature cards with title, description, benefit, screenshot placeholder
6. **Technology** — Architecture diagram, frontend, backend, database, hosting, authentication, API, cloud, security
7. **Market** — Target users, primary/secondary users, partners, government, businesses; TAM/SAM/SOM
8. **Business Model** — Revenue streams (subscription, commission, advertising, licensing, enterprise, government, marketplace); Business Model Canvas summary
9. **Competitive Advantage** — Comparison table with competitor strengths, weaknesses, and our advantage
10. **Implementation** — Timeline, milestones, current progress, completed modules, future roadmap
11. **Team** — Founder, developers, designers, partners, advisors (placeholders if unavailable)
12. **Closing** — Mission, vision, call to action, website, QR code placeholder, contact, logo

## Image Rules

Every slide should contain visuals. Priority: real screenshots → application mockups → architecture diagrams → icons → illustrations → professional placeholders. Never create text-only slides.

## Placeholder Rules

If an image is unavailable, generate a placeholder describing exactly what image should exist. Example: `[IMAGE PLACEHOLDER — Landing Page Screenshot]`.

## Visual Style

Modern startup aesthetic — minimal, Apple/Stripe/Linear/Notion/OpenAI inspired. Clean, professional, lots of whitespace.

## Typography

Title 44px, Subtitle 28px, Body 22px, Caption 18px.

## Color Palette

Extract automatically from logo. If unavailable, generate primary, secondary, accent, neutral, background, text, buttons, and chart colors.

## Icons

Use only one icon family. Recommended: Lucide. Never mix icon styles.

## Charts

Generate charts when applicable — revenue, growth, users, roadmap, market, competition, timeline, analytics.

## Speaker Notes

Generate notes for every slide. Notes should expand, explain, tell a story, provide transitions, and fit presentation timing.

## Timing (5-minute pitch)

Problem 30s, Solution 40s, Features 50s, Technology 45s, Market 35s, Business 35s, Competition 35s, Roadmap 30s, Closing 25s.

## Q&A Preparation

Automatically generate 20 likely judge questions. Each includes question, answer, supporting evidence, and recommended slide.

## Backup Slides

Automatically create: Database Schema, System Architecture, API, Security, Scalability, User Journey, Financial Projection, Market Research, Survey Results, Technology Stack, Risk Analysis, Deployment, Future Features.

## Branding Rules

Always use the application logo, colors, typography, screenshots, and icons. Never replace branding.

## Writing Style

Professional, investor-ready, simple English, confident, evidence-based. No buzzwords. No unnecessary marketing language. One key message per slide.

## If Project Name is BYAHE365

Automatically emphasize: Digital Tourism, Mobility, Transportation, Food, Accommodation, Events, Marketplace, LGU Partnership, Provincial Tourism, Oriental Mindoro, MIMAROPA, Digital Transformation, Tourism Super App.

Never describe Byahe365 as only a booking app. Always describe it as "The Digital Tourism & Mobility Ecosystem for Oriental Mindoro."

## Output

Produce: Presentation Outline, Slide Content, Speaker Notes, Image Placeholders, Suggested Icons, Suggested Charts, Animations (minimal), Backup Slides, Q&A Guide, Final Presentation Checklist.

## Final Quality Checklist

Before completing verify: branding consistent, logo used correctly, colors match, one idea per slide, visual-first design, images on every slide, minimal text, strong storytelling, competition-ready, investor-ready, uses actual application features, uses existing screenshots when available, uses placeholders when screenshots missing, speaker notes included, Q&A included, professional enough for national innovation competitions.
