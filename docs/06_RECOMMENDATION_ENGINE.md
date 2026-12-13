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
- On a clearly cold or hot day, a piece whose seasons exclude that day is held back while an in-season look can still be completed. Pinned pieces are always honoured.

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

### Weather fit (implemented)

The engine never infers fabric from a photo. It reads the attributes reviewed on the intake form.

- **Garment insulation** is 0 (lightest) to 1 (heaviest). It comes from the warmth level. When that was left at its default of 2, the reviewed garment type and season tags stand in. A garment reviewed for spring or summer only is capped at warmth 2; one reviewed for autumn or winter only is raised to warmth 3.
- **Needed insulation** comes from the forecast high (70%) and low (30%), shifted by the comfort bias. It is 0 at 30°C and rises by 1 for every 14°C colder, up to 1.9.
- **Look insulation** is the weighted sum of its pieces: top or dress 1, outerwear 0.7, bottoms 0.3, footwear 0.15, headwear and accessories 0.1.
- **Weather subscore** is how close the look insulation is to the needed insulation (a gap of 1.5 or more scores 0), reduced by the weight of every piece whose seasons exclude the day (top or dress 0.5, outerwear 0.4, bottoms and footwear 0.25, headwear and accessories 0.1).
- **Season rule:** a day needing 0.85 or more is cold and every piece must suit autumn or winter. A day needing 0.25 or less is hot and every piece must suit summer. In between, any season is allowed.
- **Layer:** the outerwear that brings the look closest to the needed insulation is added, or none when the look already fits.
- **Reasons:** `weather_warm` or `weather_light` is reported only when the subscore is at least 0.7 and every piece suits the day. When no in-season look can be completed, every piece is allowed and `season_gap` names what the wardrobe lacks.
- **No forecast:** no season rule, no layer unless pinned, a neutral 0.5 and no temperature claim.

Rain probability is fetched but not scored yet; the wardrobe holds no footwear or fabric data to use it.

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
- A cold day never pairs a summer-only top while an in-season top exists.
- With nothing in season, the look is still built and `season_gap` is reported.
- A pinned out-of-season piece stays and gets no weather-fit reason.
- Scheduler fills exactly 10 dates if eligible and empty; existing manual plans stay unchanged by default.
- A 2-outfit wardrobe can still plan 10 days with repeated valid looks.
