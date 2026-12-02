# 03 — Visual Design System

**Source:** visually estimated from the supplied iPhone screenshots. These are **starting tokens, not measured source code**. Tune after screenshot comparisons on matching viewport sizes.

## Color tokens

| Token | Initial hex | Use |
|---|---|---|
| `background` | `#FFFFFF` | screen body |
| `primary` | `#FF8A19` | active nav icon, primary CTA, selected date |
| `primarySoft` | `#FFF2E2` | faint accent backgrounds |
| `inkWarm` | `#7A2D11` | headings, title body |
| `textSecondary` | `#B45D36` | supporting labels/descriptions |
| `inkNeutral` | `#242124` | inactive nav, clothing metadata |
| `borderSoft` | `#EFE5DF` | separators/input borders |
| `surface` | `#FFFFFF` | cards, sheets |
| `error` | theme semantic | errors (must pass contrast) |

Reference bright orange appears roughly `#FF8A19`–`#FF901A` in screenshot samples. Use one theme token rather than several arbitrary oranges.

## Type

Use platform system font for MVP (iOS SF-like feel and Android system default), with possible later custom font. Suggested scales:

- Screen heading: 18–20sp, weight 600–700.
- Section heading: 18sp/600.
- Body: 14–16sp/400–500.
- Supporting caption: **at least 12sp** where space permits; avoid screenshot's barely legible tiny descriptions.
- Button: 15sp/600.
- Support system text scaling without clipping.

## Layout and spacing

- 4dp base spacing steps: 4, 8, 12, 16, 20, 24, 32, 40.
- Horizontal screen gutters: 20–24dp; wardrobe grid 12–16dp horizontal gutter and 12dp inter-column gap.
- Cards: minimal shadows or none; ample whitespace. The reference shows near-borderless images on white.
- Primary action pill: approx. 50–54dp tall, large radius (26–28dp).
- Standard tappable target: **48x48dp** minimum where possible; keep accessible even if visual icon is smaller.
- Bottom navigation: content-aware height ~72–84dp incl. label, with safe bottom inset.
- Add-photo frame: orange dashed rounded rectangle, centered above primary button, not stretched to full viewport width.

## Widget specs

- `AppScaffold`: safe area + consistent light canvas and shell.
- `PrimaryButton`: orange fill, white icon/text, disabled/loading behavior.
- `DatePill`: selected orange capsule; day label and date number stacked; selectable semantic.
- `ClothingTile`: transparent-cutout image using `BoxFit.contain`, title, two-line summary, small wear count + color dot; avoid stretching image.
- `CalendarCell`: number + miniature cutouts or plus action; consistent row height.
- `ImageUploadZone`: dashed rounded border + camera icon + two-line instruction.
- `OutfitPreview`: independent layered/stacked transparent item thumbnails with semantic item names; no generated composite required in MVP.

## Screen composition notes

- **Home:** The screenshot intentionally has very large vertical whitespace around the top/bottom garment cutouts. Preserve airy layout rather than filling it with cards.
- **Calendar:** Compact type and tiny image previews on dense grid. For accessibility use focusable day cells and a detail sheet rather than relying solely on miniature content.
- **Wardrobe:** Two-column scrolling layout with generous vertical rhythm and centered cutouts. Text must stay legible.
- **Add:** Top app bar and centered dashed target; bottom-aligned prominent CTA + secondary gallery action.

## Responsive rules

- Base reference roughly 394–404 pixels wide and 859–872 high in *image pixels*, not guaranteed logical dp.
- Respect `MediaQuery` for device pixels, text scale, insets and keyboards; don't hardcode reference screenshot height.
- Narrow phone: keep 2 columns if tile content readable; otherwise allow layout adjustments. Tablet: center content with max width and 3–4 columns.
- Support light theme first. Dark theme is a later feature; don't accidentally inherit contrasting dark system colors on white screens.
- RTL support planned for Arabic: use directional padding/alignments (`EdgeInsetsDirectional`, `AlignmentDirectional`), not hard-coded `left`/`right` everywhere.

## Image asset policy

Use created mock product illustrations, photographed self-owned samples, or correctly licensed stock with transparent backgrounds. **Do not ship the four screenshots or extract proprietary garment photos as app imagery.**

## Visual QA checklist

- Match reference hierarchy, relative whitespace, orange emphasis and nav positions.
- Text baseline and font weight consistent across screens.
- No cropping of garment cutouts, no render overflow at small screens and large text.
- Selected navigation and dates distinguishable by shape/text, not color alone.
- Dark status icons remain visible on white background.
