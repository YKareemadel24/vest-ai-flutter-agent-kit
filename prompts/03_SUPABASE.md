# Copy/paste into your coding agent — Prompt 03: Auth + Supabase

Preserve local wardrobe backup and restore from P1-10. The [feature gaps](../docs/01_PRODUCT_SPEC.md#feature-gaps-against-the-vest-ai-showcase) record the current manual encrypted transfer workflow. Automatic sync needs a defined encryption model and verification across two devices.

Read `AGENTS.md`, `docs/04_ARCHITECTURE.md`, `docs/05_DATA_MODEL.md`, `docs/08_API_CONTRACTS.md`, `docs/10_TESTING_AND_SECURITY.md`, and the Phase 2 tasks in `docs/09_IMPLEMENTATION_PLAN.md`.

Implement **P2-01 to P2-03 only** in small commits: Supabase dev configuration, versioned migrations (including all user-owned tables and correctly scoped RLS), email auth UI/state, and Supabase repository implementations that conform to existing interfaces. Preserve `demo` mock mode. Do not add AI/image provider keys to the Flutter binary. Add tests for ownership and two-user access. If a live Supabase project is not configured, produce migrations + setup instructions and mock integration tests; do not fabricate deployed credentials or claim end-to-end tests passed. Run format, analyze, test and summarize verified/unverified work.
