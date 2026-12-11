# 07 — Image Intake, Background Removal and Classification

## Product behavior

User can **take a photo** or **choose from Photos**, automatically remove background, infer clothing attributes, review/correct labels, then save to Wardrobe. This was stated by the reference app's creator; vendor/models and exact performance are unknown.

## Pipeline

P1-09 runs a heuristic foreground-extraction pass on the device: a flood fill from the photo border with a tolerance adapted to border variation, so plain and evenly lit gradient backgrounds clear while cluttered borders are rejected and the original is kept. It also suggests the dominant garment colour, which the user can apply or edit. The review form keeps the original available and saves the selected version after confirmation. Arbitrary/cluttered scenes still need the provider pipeline below (Phase 4), not this heuristic. The provider pipeline below covers the later Phase 4 workflow.

```text
User taps Take Photo / Choose from Photos
  ↓ permission + input validation
Local preview (user can cancel)
  ↓ explicit user action to process/upload
Upload original (private Supabase Storage)
  ↓ authenticated function creates processing job
Server checks owner, mime, size, safely decodes image
  ↓ background removal provider adapter
PNG/WebP cutout + resized thumbnail (private bucket)
  ↓ vision classifier adapter: category, colors, style hints
Normalize taxonomy + confidence/unknown states
  ↓ client review form; user can edit every field
Save confirmed metadata to wardrobe_items
  ↓ status = completed
Wardrobe tile shows cutout
```

## Processing states

`not_started → selected → uploading → processing → review_required → saving → completed`.

Failures can occur at selection, network, provider timeout, unsafe/invalid input, inference or save. At every failure, show a clear retry/cancel and ideally a **manual-entry with original image** fallback. Use idempotency key to avoid duplicate processing jobs on retries.

## Providers

- `BackgroundRemovalService`: server-side adapter to a provider like remove.bg or self-hosted segmentation model.
- `ClothingTaggingService`: server-side vision-capable model or model specifically trained for garment labels.
- `ImageStorage`: private Supabase Storage.
- Do not hardcode a model or promise instant background removal: latency and costs vary.
- An SDK/provider that requires secret authentication must **never** run directly in client Dart.

## Classification output proposal

```json
{
  "name_suggestion": "Pink crew-neck T-shirt",
  "category": "top",
  "subcategory": "t-shirt",
  "primary_color_hex": "#E8A0BE",
  "secondary_colors_hex": [],
  "style_tags": ["casual"],
  "season_tags": ["spring", "summer"],
  "coverage_tags": ["short_sleeve"],
  "confidence": {"category": 0.93, "color": 0.78},
  "needs_user_review": true
}
```

This is **sample data**, not observed output. Scores must be reported only if the actual provider returns meaningful calibrated confidence.

## Privacy and security

- Ask photo/camera permissions only on action; explain use.
- No face/body image needed to add a garment; encourage a photo of the clothing alone.
- Do not export photo to external AI provider without informing user in product privacy disclosures.
- Validate image file type/size on server, strip metadata where appropriate, ensure private object paths and short-lived access URLs.
- Consider server-side retention/cleanup policy for original uploads and failed jobs.

## MVP fallback

- Phase 0: simulate intake through local image picker/mock progress and **manual metadata form**; never display “AI detected” as fact.
- Phase 2: private upload and manual metadata without AI.
- Phase 4: add background removal + inference behind a feature flag; keep manual fallback.

## Acceptance

- Cancel photo picker never creates item or job.
- Failed background removal doesn't lose original photo/metadata draft.
- User can correct wrong category before save.
- Duplicate tap/retry doesn't create duplicate wardrobe records.
- User B cannot fetch/modify User A's image or processing job.
- User sees honest progress/loading and no fabricated success.
