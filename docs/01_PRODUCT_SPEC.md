# 01 — Product Requirements (PRD)

## Product

**Working name:** AI Wardrobe. **Platform:** Flutter on Android/iOS. **Core promise:** “Use the clothes you own to build suitable outfits and plan what to wear.”

## Source observations (from supplied material)

- The four supplied screenshots correspond to **Home**, **Calendar**, **Wardrobe** and **Add Clothing Item**.
- The author's Arabic description states that AI suggestions should use the owned wardrobe, actual/predicted weather, color-wheel compatibility and recognizable fashion pairings.
- Supports men's, women's and hijab/modest styling.
- Users can add basic catalogue pieces or use gallery/camera photos with background removal + classification.
- Users can manually compose outfits, request AI suggestions, and schedule upcoming **10 days**.
- The screenshots show one specific UI state; implementation details, authentication behavior, and exact AI model are unknown.

## Feature gaps against the Vest AI showcase

The November 24, 2026 review compared the Pixel 10 Pro preview with the features advertised on the [Vest AI website](https://vestaiapp.vercel.app/).

| Advertised feature | Pre-Supabase Flutter implementation | Remaining work |
|---|---|---|
| Live weather-based styling | P1-07 adds a city choice and date-specific Open-Meteo temperatures. P1-08 uses them to rank saved looks by warm layers. | Phase 3 adds richer wardrobe matching and user styling preferences. A commercial release needs an approved forecast plan. |
| Automatic clothing cutouts | P1-09 automatically previews on-device cutouts for plain, contrasting backgrounds. Users choose the original or cutout and confirm on save. | Phase 4 adds opt-in server segmentation and editable clothing suggestions in configured account builds. Hosted provider quality still needs device verification. |
| Outfit repeat prevention | P1-08 rotates saved looks using recent wear records and plans. Calendar fills open dates for 10 days and preserves existing plans. | Phase 3 expands suggestions to new combinations of owned garments. |
| Cost-per-wear analytics | P1-06 stores optional purchase amount and currency per garment. Item details divide price by recorded wears and handle missing prices or zero wears. | Portfolio-level analytics remain outside this milestone. |
| Encrypted cross-device sync | P1-10 transfers wardrobe data and photos through password-protected backup files with confirmed restore. | This milestone uses manual file transfer. Automatic sync and concurrent-edit handling remain open. |

## Users and jobs-to-be-done

- **Everyday user:** Add owned clothing once and get useful daily suggestions.
- **Planner:** Assemble and adjust outfits for calendar dates and avoid unnecessary repetition.
- **Coverage-conscious user:** Set modest/hijab preferences without having to fight unsuitable suggestions.
- **Minimal-data user:** Use basics and local demo UI before connecting accounts.

## MVP scope and release milestones

### MVP A — UI and local workflows (no cloud required)

- Four screenshot-referenced screens with original app identity.
- Navigation: Home, Calendar, Wardrobe, Add.
- Seeded wardrobe data and placeholder cutout images.
- Search/filter, view an item, locally add/edit/delete an item (can use mock/local repository), select calendar dates, manually create an outfit, schedule it.
- Empty/loading/error states; screen reader and small screen support.

### MVP B — real persisted product

- Supabase email sign-in or supported auth flow; per-user wardrobes.
- Storage upload and metadata persistence, CRUD, schedule persistence.
- Weather by user-selected location; rule-based suggestions and explanations.
- Basic 10-day planning (only weather-aware when forecast data exists).

### MVP C — AI-assisted intake

- Upload camera/gallery; server-side background removal; classification/color/style tagging; user review/correction and storage.
- Suggested outfits may optionally use a server-side AI reranker; deterministic fallback remains available.

### Later, out of MVP

- Virtual try-on on a person, generative outfit images, automatic clothing purchase links, social networks, collaborative closets, wearables, advanced trend scraping, multi-device offline sync conflicts, payments.

## User journeys and acceptance statements

**Journey A — Add a garment**

1. User taps Add, chooses gallery or camera.
2. App shows preview and processing status (or mock in MVP A).
3. User sees extracted item and suggested category/colors, can correct them.
4. Save creates an item in Wardrobe that appears in search and in outfit building.
5. If processing fails, user can retry or save using manual metadata.

**Journey B — Daily suggestion**

1. User selects a city and styling/coverage preferences.
2. Home shows a real selected outfit, matching pieces and a clear weather attribution when valid.
3. User can view details, see reasons and swap/generate another option.
4. No eligible wardrobe combination → app explains missing pieces; it must not fabricate wardrobe items.

**Journey C — Plan 10 days**

1. User requests planning for 10 consecutive local dates, selecting a start date.
2. Existing plans are **preserved by default**; generation fills blank days unless overwrite is explicitly confirmed.
3. Plan respects eligibility and avoids repeating identical combinations where possible.
4. Each day shows a plan preview and can be edited manually.
5. Days beyond supported weather forecast show “forecast unavailable” and use non-weather rules or request user confirmation.

## Preferences

- User-controlled styling/presentation (e.g. menswear, womenswear, flexible) — **not inferred from photos**.
- Coverage/modesty setting: standard / modest / hijab-friendly (configurable constraints; avoid making assumptions).
- Preferred styles: casual, formal, smart casual, streetwear, sporty.
- Preferred and avoided colors; climate comfort (runs warm/cold); location and time zone.
- All clothing labels remain editable after AI suggestions.

## Key nonfunctional requirements

- Android/iOS portrait-first, support common 320–430 logical-pixel widths and larger screens without clipping.
- Screen load on seeded data should not require network.
- Clear errors, state persistence for writes, input validation and zero crash paths for empty wardrobe.
- Protected per-user image ownership and account deletion path before public launch.
- Language-ready strings (start in English with AR localization architecture; Arabic copy/RTL can follow in MVP B).

## Success criteria (first usable beta)

- User can add and save an item, find it again, and include it in an outfit.
- User can plan/view outfits on calendar dates and modify them.
- Recommendations meet required clothing slots and hard constraints; reasons correspond to actual scoring features.
- In a clean demo installation, no external credentials are needed to view the four key screens.
