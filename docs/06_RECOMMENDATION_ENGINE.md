# 06 — Outfit Recommendation and Scheduling Engine

**Goal:** deterministic, explainable, user-preference-aware outfit recommendations using **only wardrobe items actually owned**. AI can supplement this later but must not be required for V1.

P1-08 ranks complete saved outfits using the prior seven calendar days and available daily temperatures. The local planner uses the same ranking to fill open dates in a 10-day window. The rules below describe the broader Phase 3 engine.

## Inputs

```text
RecommendationRequest {
  user_id
  local_date (YYYY-MM-DD)
  city/timezone
  weather?: {temp_min_c, temp_max_c, feels_like_c?, rain_probability?, condition, source, retrieved_at}
  occasion?: casual | smart_casual | formal | sporty | other
  preferences: {coverage_mode, preferred_styles, avoid_colors, comfort_bias}
  wardrobe_items[] (available/non-deleted only)
  recent_wear_history[]
  pinned_item_ids[] / excluded_item_ids[]
  random_seed? (for deterministic tie-break)
}
```

## Step 1: Hard constraints

Reject candidates if:

- One or more required slots are missing. Standard: **top + bottom + footwear** OR **dress + footwear**; optional layers and accessories can enhance suitability.
- A garment isn't present or is deleted/archived; users must own every suggestion piece.
- Item conflicts with explicit user coverage settings (e.g. modest/hijab-friendly styling needs sufficient coverage and, if requested, head covering). Coverage tagging must be user-reviewable.
- Item explicitly excluded for that date or outfit.
- Same physical item assigned twice in conflicting slots.
- Style/occasion is explicitly incompatible where user picked a hard requirement (e.g. formal shoes for formal outfit rules).

**Important:** hijab-friendly outfit structures may require top length, sleeve coverage, bottom coverage, outer layer and optional/required headwear according to **user's chosen preferences**, not a binary gender classifier.

## Step 2: Generate valid combinations

- Partition clothing by domain category/slot.
- Pre-filter categories and use sensible bounded candidate sets to avoid combinatorial explosion.
- Compose compatible templates: `top + bottom + footwear (+layer/headwear/accessory)` or `dress + footwear (+layer/headwear/accessory)`.
- Build top N candidates (e.g. 30) and score; do not enumerate millions of items synchronously on UI thread.

## Step 3: Score 0–100

Proposed initial weights (may be tuned via tests/user feedback):

| Component | Weight | Explanation |
|---|---:|---|
| Weather appropriateness | 30% | Heat, layering, rain compatibility |
| Color harmony | 25% | Neutral pairings, analogous/complementary color relationships |
| Style/occasion coherence | 20% | A coherent casual/formal/streetwear combination |
| Comfort/preferences | 15% | Personal styles, avoided colors, requested coverage after hard filters |
| Rotation/novelty | 10% | Avoid repeating recently worn items/outfits |

`score = Σ(weight_i × subscore_i)` where each subscore is 0–100. A missing **optional** weather input must be marked unknown; either use a documented weight redistribution among known components or explicit neutral weather scoring, and never claim “weather appropriate” without evidence.

### Weather guidelines (illustrative, not universal)

- Hot: favor breathable/lightweight pieces, less layering.
- Cool: favor layers and closed footwear.
- Rain: avoid rain-inappropriate footwear/fabrics where known.
- Do not infer fabric from item photo with high certainty; user may edit fabric/season tags.
- Use forecast source, location and local date. Forecast might be missing for day 10; fall back transparently.

### Color harmonies

- Normalize colors to HSV/HSL hue family with separate neutral classification (black/white/gray/beige/brown).
- Prefer neutral + a controlled accent; analogous hues; restrained complementary contrast; exact color compatibility is context-sensitive.
- Do not use naive “red + green always bad” logic; allow user preference overrides.
- Multi-colored garments can be represented by primary/secondary colors; cap one noisy statement piece by default.

### Explanation contract

Return truthful reason codes with evidence, e.g.:

```json
{
  "score": 86,
  "reasons": [
    {"code": "color_neutral_balance", "message": "Neutral trousers balance the pink top"},
    {"code": "recent_rotation", "message": "These pieces haven't been worn recently"}
  ],
  "weather_status": "available"
}
```

Never generate a reason claiming a weather temperature or user preference absent from the input.

## Scheduling 10 consecutive local dates

1. Identify start local date in user's timezone.
2. Load existing planned outfits and wardrobe once.
3. For each date, obtain forecast if available; mark `weather_status=available|unavailable|stale`.
4. **Default to filling empty days only**. Preserve user-created days unless explicit overwrite scope is approved.
5. Rank candidates with a short-term repetition penalty against the already selected days. Prefer different full combinations, and reduce repeating a garment on consecutive days where possible.
6. Save in a transaction or using an idempotent server operation. On partial failure report which days were scheduled; don't silently show all 10 as completed.
7. Users can manually swap items and replan only selected dates.

## Edge cases

- Empty wardrobe → guidance to add items; don't fabricate a look.
- No footwear / incomplete slots → list missing categories.
- Single viable outfit → allow justified repetition, don't make invalid combinations just to force variety.
- No location/weather → weather-independent styles; no temperature claim.
- Forecast horizon less than 10 days → mark unavailable days and score with known inputs only.
- Non-standard combinations (dress/abaya/tunic + layers) → template support and coverage preference behavior.
- No preferred colors entered → defaults still work.

## Unit test fixtures

- Every recommended piece belongs to the input wardrobe.
- 30°C suggestion beats a heavy layered look when equivalent options exist.
- Coverage setting rejects uncovered outfit when user explicitly requires coverage.
- Color scoring is symmetric for two hues when otherwise equivalent.
- The same seed/input produces identical top-N order.
- Missing weather never invents a temperature-related reason.
- Scheduler fills exactly 10 dates if eligible and empty; existing manual plans stay unchanged by default.
- A 2-outfit wardrobe can still plan 10 days with repeated valid looks.
