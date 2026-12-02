# AI Wardrobe completion checklist

Based on the [product scope](../../01_PRODUCT_SPEC.md) and [task tracker](../../09_IMPLEMENTATION_PLAN.md). Phases 0 and 1 are recorded as complete. Execute one task at a time and record verification in the tracker. Phases 2 and 3 are implemented. Gate 3 passed locally. Gate 2 awaits a live development Supabase run with two confirmed test users.

## 1. A user can sign in and recover their wardrobe on a second device

- [x] **P2-01** Add development Supabase migrations, ownership policies for tables and relationships, and a private media bucket under `supabase/`. Verify that migrations apply to a fresh development database and anonymous requests cannot access private records or photos.
- [x] **P2-02** Add sign-in, sign-out, session restoration and profile preferences in the auth feature and router. Keep the offline demo available. Decide what happens to existing local wardrobes when a user first signs in, and test that flow with existing data.
- [x] **P2-03** Wire authenticated repositories through `lib/data/wardrobe_providers.dart`. Verify garments, outfits, wear history and local-date plans survive sign-out and appear after sign-in on a second installation.
- [x] **P2-04** Store consented photos privately, render them through expiring signed URLs, and clean up abandoned uploads. Exercise failed uploads and expired links.
- [x] **P2-05** Run two-account integration tests for direct reads and writes, cross-owner outfit membership, calendar references and storage access. Pass before inviting external testers.

Phase 2 checkboxes track implementation. See the task tracker for the open hosted acceptance gate. Local wardrobes migrate only through an explicit encrypted backup restore.

## 2. A user can get a new outfit assembled from clothes they own

- [x] **P3-01** Extend weather settings and profiles with time zone, temperature comfort, style, color and explicit coverage preferences. Verify edits survive restart.
- [x] **P3-02** Extend the existing weather adapter with forecast caching, freshness and failure states. Test offline use and dates outside the forecast horizon. Confirm forecast-provider terms for the intended release.
- [x] **P3-03** Implement deterministic outfit generation from owned garments. Cover required slots, alternative templates, coverage constraints, color harmony, weather and rotation. Test an incomplete wardrobe and return a specific missing-piece reason.
- [x] **P3-04** Connect Home and outfit details to generation, explanations, swaps and exclusions. Verify regeneration respects pinned items and the displayed reasons match the selected pieces.
- [x] **P3-05** Connect the existing 10-day calendar fill to generated combinations. Test a partially planned window, scarce outfits, forecast gaps and local dates across a month boundary.

**Feature-complete beta check:** Sign in, add garments, request an explained outfit, schedule it, then reopen the account on another device and recover the same plan.

## 3. A user can turn a real photo into a reviewed garment

- [ ] **P4-01** Add authenticated, owner-scoped processing jobs under `supabase/functions/`. Repeating a request must reuse its job.
- [ ] **P4-02** Add server-side complex-background removal and thumbnail generation. Extend intake review with progress, retry and original-photo fallback.
- [ ] **P4-03** Suggest editable category, color, coverage and style tags. Test unknown classifications and preservation of user corrections.
- [ ] **P4-04** Finalize only after review and confirmation. Test duplicate submissions, missing output, timeout, rate limits and manual save during a provider outage.
- [ ] **Product-scope follow-up:** The product describes adding basics from a catalogue. Intake currently offers a sample photo. Decide whether the release includes a browsable basics library. If included, verify a user can select a basic, confirm ownership and use it in the builder.

## 4. Public release

- [ ] **P5-01** Externalize strings and verify Arabic right-to-left layout, large text, screen reader labels and touch targets across the main journeys.
- [ ] **P5-02** Add privacy-conscious error reporting and verify image caching and scrolling with a realistically sized wardrobe. Keep photos and personal metadata out of diagnostics.
- [ ] **P5-03** Add account export and deletion, external photo-processing disclosure and retention controls. Verify deletion covers database records, photos and processing artifacts.
- [ ] **P5-04** Finalize branding, package identifiers, release signing, store copy and release builds. Launcher icons already exist. On physical Android and iOS devices, test camera/gallery permissions, encrypted backup transfer and restore, account isolation, and the add-to-plan journey. Capture updated screens on narrow and standard phones.

Resolve launch languages and markets before localization, and provider budget and retention before enabling remote processing. Advanced offline conflict resolution and optional AI outfit reranking can follow the MVP.
