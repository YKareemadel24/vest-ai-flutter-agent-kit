# 11 — Decisions, Assumptions and Open Questions

## Decisions to use immediately (adjust later if the owner asks)

| Area | Working decision | Why |
|---|---|---|
| App branding | **Vest AI** (decided 2026-12-11) | The shipped UI, welcome guide, and Google OAuth branding already present as Vest AI. Aligning the package name (`ai_wardrobe_app`), app title, and docs is a separate rename sweep under P5-04; until then expect mixed naming in code/docs. |
| First milestone | Four visible screens with mock data | Fast feedback, no paid APIs |
| State/router | Riverpod + go_router | Consistency and testability |
| Backend | Supabase plus optional Edge Functions | Least initial infrastructure |
| Outfit engine | Deterministic rules + reason codes | Works without expensive inference |
| Add flow | Camera/gallery → review form → save | User controls incorrect AI labels |
| Scheduling | 10 consecutive local dates, don't overwrite by default | Predictable and safe |
| Weather location | User-selected city | Avoid needless precise GPS requirement |
| Styles/coverage | Explicit user settings | Avoid guesses from pictures |
| Account sync | Refresh from the account screen on open, resume, or tap | Multi-device visibility without background polling |
| Account deletion | Confirmed in-app action through a JWT-verified Edge Function | Removes Auth, wardrobe rows, and private photos together |
| Language | English strings first, Arabic-ready architecture | Reference UI is English; original description is Arabic |

## Outstanding product questions (do not block Phase 0)

1. Vest AI rename sweep: package/bundle identifier, app title, and docs still say AI Wardrobe (decision recorded above). Logo and owned placeholder clothing images?
2. Primary target: men's, women's, hijab/modest or a combined configurable audience? Exact coverage templates?
3. Is phone login, email/password or guest first-run required?
4. Is offline wardrobe editing essential for public release, or only demo mode?
5. What is the first supported market/currency/language (English/Arabic/both)?
6. Forecast vendor, geographic coverage, cost caps and terms?
7. Background removal/model provider, pricing, privacy and desired retention?
8. Does a single date allow more than one outfit (morning/evening)? Spec assumes **one**.
9. Does “10 days” mean today + 9 or tomorrow + 9? Spec accepts explicit start date.
10. Are community trending looks/content sources licensed and permitted? MVP uses internal styling rules, not scraped assets.
11. How should garment cleaning/availability, favorite outfits and seasonality be handled after MVP?
12. Which visual deviations from reference are acceptable for accessibility, licensing and responsiveness?

## Key uncertainties in the supplied reference

- No actual demo video, interaction states, full app navigation, fonts, code, APIs or real model behavior were supplied.
- Some bottom-bar examples show a camera, others show '+'; the spec chooses a unified Add flow.
- The screenshots' clothing images are tiny and should not be treated as an official image library.
- “Based on 23° weather” is reference screenshot text, **not a current weather observation or API response**.
- The Calendar screenshot month and dates are visual samples, **not evidence of real scheduled user data**.

## How an agent should resolve ambiguity

- If a gap doesn't block the assigned task, choose the simplest reversible option, implement it, and record it here.
- If a gap changes user data/security or core workflow, implement a safe fallback and flag it for owner review.
- Never invent proprietary Vest AI behavior just to make the clone look more feature-complete.
