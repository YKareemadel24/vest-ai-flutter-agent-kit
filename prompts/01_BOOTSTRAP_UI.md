# Copy/paste into your coding agent — Prompt 01: Flutter Scaffold + Shell

You are my Flutter coding agent. Read `AGENTS.md`, `README.md`, `docs/01_PRODUCT_SPEC.md`, `docs/02_SCREEN_SPECS.md`, `docs/03_DESIGN_SYSTEM.md`, `docs/04_ARCHITECTURE.md`, and `docs/09_IMPLEMENTATION_PLAN.md`. Inspect `reference_images/`.

Implement **only P0-01, P0-02 and P0-03** (do NOT implement Supabase, auth, AI or any live API).

Specific tasks:
1. If no Flutter app exists, create one using a safe identifier `ai_wardrobe_app`; if one exists, integrate without overwriting it.
2. Add current compatible stable dependencies for Riverpod and go_router (minimal extras only).
3. Build centralized theme tokens, shared typography, primary button, date pill, clothing tile (allow original placeholder illustrations), empty state, and app shell.
4. Add routes for Home, Calendar, Wardrobe, Add and proposed details/review placeholders. Home/Calendar/Wardrobe share navigation state; Add opens full screen.
5. Make each tab navigable with meaningful temporary content and accessible icon labels.
6. Create deterministic seeded mock garment and outfit fixtures behind repository interfaces.
7. Add widget tests verifying navigation and no crash.

Acceptance: `flutter run` launches offline; `dart format .`, `flutter analyze`, and `flutter test` pass. Report exact commands/results and which Phase 0 task should follow. **Stop after these tasks.**
