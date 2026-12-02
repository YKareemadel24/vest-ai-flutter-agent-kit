# Copy/paste into your coding agent — Prompt 02: Local Wardrobe

Use the [feature gaps](../docs/01_PRODUCT_SPEC.md#feature-gaps-against-the-vest-ai-showcase) as the baseline. Preserve P1-06 purchase prices during garment edits and derive cost per wear from recorded wears.

Read `AGENTS.md`, `docs/02_SCREEN_SPECS.md`, `docs/04_ARCHITECTURE.md`, `docs/05_DATA_MODEL.md` and `docs/09_IMPLEMENTATION_PLAN.md`. Inspect existing code and tests.

Implement **P1-01 and P1-02 only**: local persistent wardrobe CRUD behind `WardrobeRepository` (for example a simple on-device database selected after inspecting existing app dependencies), category and search filters, editable item details, user confirmations on delete, and correct loading/empty/error states. Do not introduce Supabase or AI in this task.

Use a stable local UUID per item, user-reviewable metadata and original/permissive placeholder images. Update widget/unit tests and ensure surviving data after restart. Run format, analyze and test; list modified files and note any schema trade-offs. **Stop after P1-02.**
