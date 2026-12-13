# 10 — Testing, QA, Security and Privacy

## Testing pyramid

- **Standalone Android updates** use public GitHub metadata. On a device, verify permission denial, cancellation, retry, and upgrading a signed older build without losing wardrobe data. Reject mismatched packages, certificates, build numbers and digests. Inspect the standard APK for absence of the installer permission.

- **Unit:** date-only logic, clothing taxonomy, filters, selected outfits, weather normalization, scoring and scheduler.
- **Widget:** Home, Calendar month grid, Wardrobe search/filter, Add image path/cancel, review form, a11y labels and empty/loading/error.
- **Update tests** use a fake store for launch prompts, background downloads, restart, required updates, App Store actions and Settings. Verify that a late response after a timeout cannot replace a retry and that a postponed restart reopens without another download.
- **Integration:** full item-add/build/schedule journey; process/retry state; auth and per-user storage isolation.
- **Visual:** compare individual screens to reference images at matched approximate viewport sizes; use golden snapshots once layout is stable.

## Phase 0 fixture tests

| Test | Expected |
|---|---|
| Launch with seeded demo data | Home without crash/network |
| Switch Home → Wardrobe → Calendar | Selected tab consistent; state preserved |
| Month Nov 2026 starts on Sunday | Day 1 correct under Sun header |
| Search “hoodie” | Relevant garment displayed; clear search restores grid |
| Filter no matches | Helpful empty state with reset |
| Gallery picker cancelled | No garment created; returns to Add screen |
| Narrow viewport + high text scale | No important clipped/overlapping UI |

## Domain recommendation tests

See `06_RECOMMENDATION_ENGINE.md` for fixtures. Add property-like tests for: uniqueness of garment IDs per outfit; all IDs owned; weather missing fallback; calendar date correctness; scheduler preservation and deterministic tie-breaks.

## Data/security tests

- Cross-user RLS tests for **every table**: list/get/insert/update/delete.
- Indirect ownership through `outfit_pieces`: cannot reference another user's item or outfit even if UUID is known.
- Storage private bucket: A's signed image path not viewable by B through normal API routes; server cannot be tricked by path prefix.
- Edge Function verifies auth and item ownership; rejects path traversal/invalid image MIME and oversized uploads.
- Request idempotency on processing/10-day schedule prevents duplicate jobs and plans.
- Secret scanning on commits/CI; no provider API keys in mobile bundle.
- Background removal and vision models may process personal photos: disclose processors/retention and allow deletion.
- Update checks contact Google Play or, on iOS, `itunes.apple.com` with the bundle ID and storefront country. Failed checks leave the app usable. Verify priority-5 and interrupted immediate updates on a Google Play test track and the App Store sheet on an iPhone before release.

## Performance/robustness

- Grid should load thumbnails not full original images; cache and paginate as wardrobe grows.
- Heavy image decoding/scoring should not block Flutter frame rendering; avoid unbounded combinations.
- Handle offline, expired auth, slow network, provider outage, storage quota and empty data.
- Ensure every async state has retry action and isn't stuck in loading forever.

## Accessibility and localization

- Aim for text contrast compliant with WCAG AA where feasible; orange on white for small text may need a deeper variant.
- Meaningful Semantics for calendar day, selected status, each garment, photo options and icon-only actions.
- Touch targets preferably 48dp minimum, logical reading order, large-font support.
- Use localization-ready strings and date formatting; RTL directional layout when Arabic is added.

## Test commands

```bash
dart format .
flutter analyze
flutter test
flutter test integration_test  # when integration_test is configured
```

For golden tests, specify intended platform/text settings to reduce flaky diffs. Use stable mock images and deterministic fixtures.

## Definition of done per task

- No failing analyzer warnings/errors.
- Tests pass (or blocking environment issue documented).
- Handles empty/loading/error and user cancel where applicable.
- New behavior reachable from UI and not just in an unused class.
- No screenshot/brand theft in runtime assets.
- Commit-ready code + changed-file summary and manual verification steps.
