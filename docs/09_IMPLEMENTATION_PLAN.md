# 09 — Implementation Plan, Tasks and Acceptance Gates

**Execution rule:** assign **one task or one small contiguous group** to a coding agent at a time; verify and commit between tasks. Every task should end with code, tests, and a short changed-files summary. Resist “build entire app” prompts.

## Phase 0 — Runnable Flutter UI (FIRST)

**Goal:** reproduces the visible information architecture with deterministic mock data and working navigation; no credentials required.

- [x] **P0-01 Scaffold:** `flutter create`, app ID placeholder, Material 3 theme, Riverpod and go_router, bootstrap mock data mode. Add `README` run commands. **Accept:** clean `flutter run`, `flutter analyze`, `flutter test`.
- [x] **P0-02 Design system:** implement tokens and shared widgets (`PrimaryButton`, `DatePill`, `ClothingTile`, `AppShell`, `EmptyState`). **Accept:** design tokens centralized, no layout overflow in widget tests.
- [x] **P0-03 Navigation:** shell for 3 tabs + Add flow; route back and tab state preservation. **Accept:** each destination reachable; tab remains selected; Add doesn't duplicate nav bar.
- [x] **P0-04 Home:** intro header, Today's Outfit, cutout previews, weather-demo label, date strip, detail navigation. **Accept:** selecting mock date updates displayed outfit; no fabricated live weather label.
- [x] **P0-05 Calendar:** monthly grid, month navigation, item previews and '+' for empty dates, click date. **Accept:** November 2026 alignment verified and month navigation tested.
- [x] **P0-06 Wardrobe:** two-column grid, search, first category filter, clothing details route, seed 10–16 pieces. **Accept:** search/filter/empty states covered by tests.
- [x] **P0-07 Add:** reference intake layout, gallery/camera pickers or safe simulated flows, review draft route with editable fields (no fake AI claims). **Accept:** picker cancel/back clean; form validation works.
- [x] **P0-08 QA:** screenshot/golden or manual reference comparison for 4 screens at narrow and normal widths, semantics/a11y pass, remove debug demo artifacts. **Accept:** no overflow, all taps work, tests green.
- [x] **P0-09 Welcome guide:** first entry to Home introduces adding clothes, building outfits, and planning days. Widget tests verify Skip and Continue and confirm both choices persist across restart.

**Gate 0:** A first-time reviewer can launch, view four screens, switch tabs, select dates, filter items, and initiate adding a clothing item entirely offline.

Phase 0 verified on Flutter 3.47.9. Static analysis passed and all 16 automated tests passed. All four screens were reviewed in Chrome at [320 × 568](qa/phase-0-320.png) and [394 × 852](qa/phase-0-394.png) using local app assets. Widget tests also cover enlarged text and accessible control labels. Android and iOS device launch remain unverified on this host.

## Phase 1 — Functional local wardrobe + outfits

- [x] **P1-01 Local persistence:** replace in-memory data with local durable data for items/plans (choose simple appropriate local store, isolate behind repositories). Migration isn't required if this is explicitly demo-only, but document data reset behavior.
- [x] **P1-02 Clothing CRUD:** create/edit/delete image+metadata, unique IDs, validation, deletion confirmations.
- [x] **P1-03 Manual builder:** choose garments by slot, reject invalid combinations, save an outfit.
- [x] **P1-04 Calendar planning:** assign outfit to local date, view/edit/remove; existing plan replacement requires confirmation.
- [x] **P1-05 Wear tracking:** record worn on local day; show derived wear counts.
- [x] **P1-06 Cost per wear:** store optional purchase price and currency, calculate against recorded wears, and read existing garments without a price.
- [x] **P1-07 Local weather:** select a city in Settings, fetch its dated forecast, and show unavailable dates honestly. The preview uses Open-Meteo's non-commercial endpoint.
- [x] **P1-08 Outfit rotation:** rank saved outfits against recent wears and plans, use forecast temperatures when available, and fill open dates in a 10-day window atomically.
- [x] **P1-09 On-device cutouts:** remove plain contrasting backgrounds, preview the original and cutout, and save the selected image on confirmation.
  - Cutout v2 (2026-12-11): border flood-fill with adaptive tolerance and a neighbour-step limit now handles gradient/unevenly lit backgrounds and low-contrast garment edges, rejects cluttered borders (original stays available), and offers the dominant garment colour as an editable suggestion in the same review flow. Verified by synthetic tests; real cluttered phone photos and the hosted cloud-tagging accuracy remain unverified on device.
- [x] **P1-10 Encrypted transfer:** create password-protected wardrobe backup files and restore the wardrobe and photos in one transaction after confirmation.

**Gate 1:** Add item → find it in Wardrobe → build complete outfit → schedule date → restart app → plan remains; deletion handles dependent plans safely.

Phase 1 verification passed on Flutter 3.47.9 with 18 tests and clean static analysis. The tests cover the wardrobe-to-calendar workflow, confirmed cleanup, and database close and reopen. A browser smoke test imported a garment photo and verified that the image, wear record, and calendar plan persisted after reloading. Camera and photo-library behavior on physical Android and iOS devices remains unverified.

P1-06 through P1-10 passed 26 automated tests and static analysis. Android debug and web builds succeeded. The Pixel 10 Pro preview showed a live Cairo forecast and opened the 10-day planner confirmation and Android backup file picker. A native file transfer between two devices and camera intake on physical devices remain manual QA.

## Phase 2 — Auth + Supabase persistence

- [x] **P2-01 Dev Supabase env:** setup auth, schema migration, private storage, RLS all user-owned tables.
- [x] **P2-02 Sign-in/out and profile:** auth states, user preferences, error handling; demo mode remains possible for UI development.
  - The welcome screen in account builds offers email sign-in, Google sign-in and a local guest wardrobe. Widget tests verify returning to the welcome screen from guest Settings and after a guest storage error.
  - Continue with Google requests account selection on every sign-in, including after sign-out. The launch test checks the OAuth prompt. Production redirects and Google branding require hosted verification.
  - Email confirmation now offers resend, spam-folder guidance and a sign-in check on return. Widget tests cover both pending and confirmed responses. Hosted inbox delivery still requires mail logs.
  - Studio Minimal login, Google OAuth launch, and email password recovery through password update are implemented and covered by widget tests. Hosted Google consent and email delivery still need device verification. Google now opens in the system browser on mobile so the custom-scheme callback can return to the app, and the local provider is enabled in `supabase/config.toml`.
  - Account mode now has a sync screen with last-sync state, refresh on open/resume, and a manual refresh action. Account deletion uses the `delete-account` Edge Function after a destructive confirmation; deploy it per project as documented in the README.
- [x] **P2-03 Repository adapters:** replace local backend with Supabase in `dev` build, preserve interfaces and use-case tests.
- [x] **P2-04 Secure uploads:** original clothing images stored privately, signed display paths, orphan cleanup path.
- [x] **P2-05 Two-user security tests:** user A must not read/write user B data/images, including via join tables.

**Gate 2:** Authenticated data persists and is isolated between accounts; no provider secret in Dart.

**Implementation verified locally, hosted gate pending (November 27, 2026).** The account build uses email/password auth, per-account preferences, a private bucket with short-lived signed reads, and revision-checked transactional wardrobe writes. The migration and two-account SQL checks passed on PGlite with local fixtures for auth and storage. The Flutter adapter and sign-in error handling passed automated tests. A migrated development Supabase service and two confirmed test users are needed for the live authentication, upload, signed download and second-session acceptance test. See the [account setup](../README.md#account-mode-and-development-backend).

## Phase 3 — Weather + deterministic outfit intelligence

- [x] **P3-01 Location/preferences:** user-selected city/timezone, styles, coverage preferences, comfort bias.
- [x] **P3-02 Weather adapter:** current/forecast retrieval with status/error/stale handling and caching.
- [x] **P3-03 Core recommendation engine:** eligible templates, hard constraints, color/weather/style/rotation scoring and reason codes.
  - Weather fit (2026-12-13): suggestions now read each garment's reviewed seasons and warmth. Clearly cold or hot days hold back out-of-season pieces, choose the layer that fits the forecast high and low, and report `season_gap` when nothing in season can complete a look. Saved-outfit ranking uses the same model. Without a forecast, scoring stays weather-independent.
- [x] **P3-04 Home suggestions:** use actual wardrobe + weather when present, regenerate and explanation detail; gracefully handle no candidate.
  - The suggestion card now shows the weather reason beside the forecast subtitle.
- [x] **P3-05 10-day scheduler:** fill empty dates, preserve manual choices, avoid repetition where possible; forecast gaps transparent.

**Gate 3:** Recommendations are fully explainable and valid for owned garments; 10-day scheduling never invents weather or overwrites existing plans by default.

**Gate 3 verified (November 27, 2026).** The engine builds outfits from owned pieces, explains scores, honors coverage, pins and exclusions, and rotates generated combinations across open local dates. Settings persist explicit style and time-zone choices. Fresh forecasts contribute to scoring and missing/stale forecasts use other inputs. The final Flutter suite passed all 38 tests and static analysis was clean. An Android debug APK was built. Device screenshots and hosted account acceptance remain outstanding.

## Phase 4 — AI clothing intake

- [x] **P4-01 Job endpoint:** authenticated, authorized, idempotent image processing jobs with status/error tracking.
- [x] **P4-02 Background remover:** provider adapter, fallback and retry UX, normalized cutout and thumbnail.
- [x] **P4-03 Vision classifier:** category/subcategory/color/coverage/style guesses; apply taxonomy, user-confirmation required.
- [x] **P4-04 Finalize flow:** persist user-approved item, handle failed/duplicate/timeout uploads, cost/rate limits.

**Gate 4:** Photo → background cutout → editable tags → saved wardrobe works, and provider failures do not block manual entry.

Local verification passed for P4-01 through P4-04. Flutter tests cover upload consent, retries, editable suggestions, manual fallback, and confirmed media selection. Edge Function and database tests cover image decoding, provider failures, account isolation, idempotency, quotas, and transactional confirmation. Hosted deployment and a real-provider device run remain pending. See [processing setup](../README.md#server-assisted-clothing-intake).

## Phase 5 — Release readiness

- [ ] **P5-01** Localization scaffolding + Arabic/RTL review; readable text scales.
- [ ] **P5-02** Error analytics (privacy-conscious), performance/scroll optimization and media caching.
- [ ] **P5-03** Account/data export/delete workflows, privacy disclosure for processing photos externally.
  - [x] Account deletion is implemented through the `delete-account` Edge Function and a confirmed Settings action. Privacy disclosure for external photo processing remains with Phase 4.
- [ ] **P5-04** Build/release automation, icon/branding, real-device iOS+Android testing, app store permissions copy.
  - [x] Ribbon hanger launcher icons for Android and iOS, plus web app icons and favicon.
  - [x] In-app updates (2026-12-13) check at launch and from **Settings → App update**. Android supports background downloads, restart and required Play updates. iOS opens the App Store sheet. Settings restores postponed updates and offers a retry after a 20-second timeout. Analysis passed, all 91 tests passed with simulated store flows, and the Android debug APK built successfully.
  - [x] Standalone Android updates (2026-12-13) use GitHub Releases with explicit user confirmation. Both debug variants built, only the standalone APK requested install permission, analysis passed and all 96 tests passed.
  - [ ] Configure production signing, verify a signed standalone upgrade on Android, build on macOS for iOS and verify real updates through Google Play and the App Store.

**Gate 5:** Security/privacy signoff, real-device QA, no debug credentials/assets, release candidate passes app distribution checks.

## Risks to handle early

| Risk | Mitigation |
|---|---|
| Images hard to reproduce from screenshots | Create original transparent clothing placeholders; defer production imagery |
| AI produces wrong category | Editable suggestions; confidence or unknown state |
| User has incomplete wardrobe | Eligible template validation and helpful missing-piece messages |
| 10-day forecast unavailable | Explicit weather status per date and graceful fallback |
| Slow/expensive inference | Upload job + server cache + rate limit; no blocking UI |
| Supabase RLS cross-user leaks | Two-account integration tests before beta |
| Overbuilding before UI resembles reference | Strict Phase 0 mock-first gate |

## First 3 agent assignments

1. **Start:** `prompts/01_BOOTSTRAP_UI.md` → P0-01 to P0-03 only.
2. **Then:** ask agent for P0-04 and P0-05 from `docs/02_SCREEN_SPECS.md`.
3. **Then:** ask agent for P0-06 and P0-07. Finish P0-08 before backend work.
