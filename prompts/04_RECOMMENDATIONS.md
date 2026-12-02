# Copy/paste into your coding agent — Prompt 04: Outfit Intelligence

Build on the P1-07 city forecast and P1-08 saved-outfit rotation described in the [feature gaps](../docs/01_PRODUCT_SPEC.md#feature-gaps-against-the-vest-ai-showcase). Test forecast availability inside and beyond the provider horizon. Preserve manually scheduled outfits and allow repetition when only one eligible outfit exists.

Read `AGENTS.md`, `docs/01_PRODUCT_SPEC.md`, `docs/06_RECOMMENDATION_ENGINE.md`, `docs/08_API_CONTRACTS.md`, and Phase 3 of `docs/09_IMPLEMENTATION_PLAN.md`.

Implement **P3-03 first**, as a pure Dart deterministic recommendation engine with wardrobe-ownership constraints, required-slot templates, explicit coverage settings, weighted color/style/weather/rotation scores and reason codes. Handle incomplete closets and absent forecasts. Unit-test the fixtures from `docs/06_RECOMMENDATION_ENGINE.md`.

Only after P3-03 tests pass, integrate home suggestion flow and 10-day scheduler (P3-04/P3-05) as separate tasks. Do not invoke a hosted LLM yet. Confirm scheduled existing outfits are preserved by default. Report exact tests and examples of reasons grounded in scoring inputs.
