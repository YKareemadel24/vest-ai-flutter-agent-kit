# 02 — Screen Specifications and Interaction Map

**Important:** Screens S01–S04 are observed in supplied screenshots; S05+ are proposed flows necessary to make features functional.

## Shared shell and navigation

- Portrait white screen, iOS-like safe areas, compact app bar with warm brown titles and bright orange accents.
- Main bottom bar has four destinations: **Home**, **Calendar**, **Wardrobe**, **Add**. Reference varies between a camera icon and a plus sign for the fourth item; implement a single **Add** destination with camera/plus semantics depending on design approval. Hide bottom bar on the full-screen intake flow.
- Tabs should preserve state (search text, selected month/day) when switching.
- No bottom bar should cover scrolling content; use `SafeArea`, scroll padding and keyboard inset handling.

## S01 — Home (observed)

**Reference:** `reference_images/01_home.png`.

**Visible zones:** Brand name at top left; sparkle/action at top right; settings gear; “Today's Outfit”; weather text (“Based on 23° weather” in sample); spacious vertically arranged clothing cutouts; “View Outfit Details”; “Upcoming Week” row and “View Full Calendar”; date pills; bottom navigation.

**States and actions**

- Tap date pill → update selected date and outfit/placeholder.
- Tap outfit details → S07 outfit details.
- Tap calendar link → S02 calendar at selected date.
- Tap sparkle/regenerate (proposal) → request next eligible suggestion; show progress/empty/error.
- Tap settings → S08 preferences.
- When no clothes exist show a meaningful CTA to Add; when no weather exists do **not** display invented temperature.

**Acceptance:** Fits small device, does not overflow; date selection and detail navigation work; an item preview uses separate clothing thumbnails rather than a single flattened screenshot.

## S02 — Calendar (observed)

**Reference:** `reference_images/02_calendar.png`.

**Visible zones:** Centered Calendar heading; previous/next month arrows; month/year title (“November 2026” in reference); Sun–Sat weekday header; month day grid with miniature outfits/plus markers; bottom bar.

**Actions and states**

- Previous/next month navigation; select day → sheet or S07 details for scheduled outfit.
- Empty day shows '+' affordance that opens manual outfit builder/planning.
- Planned day shows small product images, not text-only markers; preserve date alignment.
- Optional generator action “Plan next 10 days” accessible via menu/floating action, not required to be identical to screenshot.
- Handle 28–31 day months, different start weekdays, local time zones, loading and empty plan.

**Acceptance:** November 2026 dates align correctly; month changes preserve selected day sensibly; persisted plans display on correct **local date**, not UTC-shifted.

## S03 — Wardrobe (observed)

**Reference:** `reference_images/03_wardrobe.png`.

**Visible zones:** Centered Wardrobe title; search icon/field and filter controls; two-column grid; item cutout image; title, truncated description; wear count and small color dot; bottom bar.

**Actions and states**

- Search by name/description and tags, case-insensitive.
- Filter category, colors, season, style (proposed filters).
- Tap item → S06 details/edit; add button → S04.
- When wardrobe empty show “Add your first item” CTA; if search has no matches show filter reset option.
- Grid must work for tall/short cards; use aspect ratio and max 2-line description truncation.

**Acceptance:** Filtering/search updates results immediately and independently; default deterministic seed demonstrates trousers/hoodie/t-shirt/shoes without using original screenshot assets.

## S04 — Add Clothing Item (observed)

**Reference:** `reference_images/04_add_clothing.png`.

**Visible zones:** Back arrow and title; vertically centered dashed orange camera target and short instruction; full-width orange “Take Photo” pill; secondary “Choose from Photos”.

**Actions and states**

- Camera opens when permission granted; permission denial provides helpful alternative.
- Gallery picker handles cancel without errors.
- Selected photo proceeds to S05 preview/confirm (proposed); loading and failure states.
- Local UI phase may use a selected-image stub or local picker without cloud processing.

**Acceptance:** Both buttons are wired, cancel returns cleanly, back works, photo isn't uploaded until user consents to processing/upload.

## S05 — Review Clothing (proposed)

- Photo preview/cutout, editable item name, category/subcategory, primary color, styles, seasons, coverage tags.
- Show “AI suggested” tags only after real completed inference. Confidence is optional; no invented confidence percentages.
- “Save item” persists the user-reviewed metadata; “Retake”, “Try again” and “Use original photo” address processing failure.

## S06 — Clothing Details/Edit (proposed)

- Large image, category, color, style, season, times worn (derived from wear history), edit/delete actions.
- Delete confirms and cleans dependent plans safely (see data model); do not leave broken outfit cards.

## S07 — Outfit Details/Builder (proposed)

- Preview from actual selected wardrobe pieces, slots (top, bottom, footwear, optional outerwear/accessory), why it matches, date schedule actions, swap item controls.
- Generate / manual mode toggle; never show duplicated item in incompatible slots.
- A user can pin favorite item or exclude a garment for a particular plan.

## S08 — Settings/Preferences (proposed)

- Location/city, temperature comfort, preferred styles, modest/hijab coverage, colors, data/permissions, account management, privacy.
- Preferences are explicit and editable. Support empty values and sensible defaults.

## Navigation routes (proposed)

| Route | Screen | Tab shell |
|---|---|---|
| `/home` | S01 Home | yes |
| `/calendar` | S02 Calendar | yes |
| `/wardrobe` | S03 Wardrobe | yes |
| `/add` | S04 Add Clothing | no (or shell with overlay, decide once) |
| `/add/review` | S05 Review | no |
| `/wardrobe/:id` | S06 Details | no |
| `/outfits/:id` | S07 Outfit Details | no |
| `/outfits/build?date=YYYY-MM-DD` | S07 Builder | no |
| `/settings` | S08 Settings | no |

## Real interactions to demo at end of Phase 0

1. App launches on Home with sample clothing cutouts and weather sample flagged as **mock**.
2. Calendar opens; month arrows and date selection work.
3. Wardrobe search and one filter work on seeded items.
4. Add screen opens from bottom nav; both input CTAs have a meaningful action (picker or UX-safe mock).
5. Details open from Home and Wardrobe; navigation back behaves correctly.
