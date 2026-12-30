---
tags: [engineering, design, plan]
updated: 2026-12-19
status: proposed
---
# UI and UX standards

The look is fixed by the prototype and [[01 Decisions]] (teal palette, word mark, glass sign-in (D62), 1:1 with the React screens). This note sets the rules that keep it consistent and easy to use.

## 1. Design system (`byahe_ui`)
| Item | Rule |
|---|---|
| Tokens | Colors, type sizes, spacing (4-pt grid), radius, shadows. Only tokens in features. |
| Balance | 60% white / 30% teal / 10% orange. Orange only for the main action and alerts. |
| Font | Plus Jakarta Sans. Sizes from the type scale only. |
| Icons | Font Awesome (same as React). |
| Components | `ActionButton`, `AppCard`, `StatusChip`, `PriceRow`, `EmptyState`, `ErrorState`, `Skeleton`, `PhotoUploadBox`, `MapView`, `ChatBubble` |
| Catalog | One "widget gallery" screen in debug builds, plus golden tests. |

## 2. Every screen has 5 states
Loading (skeleton) · Empty (what to do next) · Error (what went wrong + Retry) · Offline (banner, saved data shown) · Success.

## 3. Accessibility (WCAG 2.2 AA)
- Text contrast 4.5:1 (big text 3:1). White on orange `#F57C00` only for big bold text.
- Tap targets at least 48×48 dp.
- Works at 200% text size without cut text.
- Every icon button has a label for screen readers.
- Do not use color alone; add an icon or word (for example "Not available" + strike-through).

## 4. Role rules
| Role | Rule |
|---|---|
| Customer | 3 taps from home to "Place order". Show total, deposit and cash due before placing. |
| Rider | Big buttons (56 dp), high contrast for sunlight, one main action per screen, works with one hand. |
| Merchant POS | No pop-ups (D30). New orders blink + sound until Accept. Keyboard shortcuts on computer. |
| Merchant FOH | Phone only. Chats and deposits first. |
| Admin/CSR | Tables with search, filter and export. Confirm before any delete or money change. |

## 5. Words
- Short, friendly English. Taglish only in marketing text, after Sherwin approves.
- Buttons say what they do: "Place order", "Confirm deposit", not "OK".
- Money: `₱1,162.00`. Time: `2:34 PM`. Dates in Manila time.

## 6. Feedback and safety
- Every action gives feedback within 100 ms (pressed state, spinner).
- Destructive actions ask once with the result written out ("Cancel order #1042? The customer gets a ticket option.").
- Success shows a clear done state. No double buttons ([[No double actions]]).
- Haptic tap on rider and POS main actions.

## 7. Performance budget
| Item | Budget |
|---|---|
| App start (mid Android) | < 2 s to first screen |
| Scrolling | 60 fps on a mid phone |
| Android download size | < 30 MB |
| Web app first load (4G) | < 4 s; later loads < 1.5 s (cached) |
| Image in list | ≤ 30 KB WebP |

## 8. Test with real people
Before launch, test with 5 people per role in Calapan (customer, rider, store staff). Watch them do the core flows. Fix anything that 2 or more people get stuck on.

Related: [[Code standards]], [[QA and testing]], [[Phase A - Prototype UI]].
