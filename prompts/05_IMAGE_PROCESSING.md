# Copy/paste into your coding agent — Prompt 05: Camera / Image Pipeline

Preserve the P1-09 on-device cutout for plain backgrounds and the original-photo fallback described in the [feature gaps](../docs/01_PRODUCT_SPEC.md#feature-gaps-against-the-vest-ai-showcase). For server-assisted results, verify the artifact is ready and reviewable before saving. Keep manual intake available after failure.

Read `AGENTS.md`, `docs/07_IMAGE_PIPELINE.md`, `docs/05_DATA_MODEL.md`, `docs/08_API_CONTRACTS.md`, `docs/10_TESTING_AND_SECURITY.md`, and Phase 4 tasks in `docs/09_IMPLEMENTATION_PLAN.md`.

Implement **one vertical slice at a time** beginning with secure authenticated upload and an idempotent processing-job contract. Add a provider adapter for background removal (server-side credentials only), a vision tagging adapter, and a review/edit screen. Keep manual metadata entry fully functional if inference fails. Strictly validate storage ownership, MIME, file size, retry/idempotency, and never claim successful processing until output is ready. Keep third-party provider selection configurable. Add unit/integration tests with fake provider adapters; do not make paid API calls in tests. Report any deployment/configuration steps and test results.
