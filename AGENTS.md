# AGENTS.md — Instructions for Coding Agents

You are implementing **AI Wardrobe**, a Flutter mobile app specified by `docs/` and the four `reference_images/` screenshots.

## Required behavior

1. **Read first:** `README.md`, `docs/01_PRODUCT_SPEC.md`, `docs/02_SCREEN_SPECS.md`, `docs/03_DESIGN_SYSTEM.md`, `docs/04_ARCHITECTURE.md`, and the current task from `docs/09_IMPLEMENTATION_PLAN.md`.
2. **Work one task at a time.** If assigned Phase 0, do **not** implement real auth, real AI or live backend.
3. Treat **reference screenshots and creator description as observed facts**. Treat fields not visible or described (e.g., onboarding content, settings layout, animations) as proposed; don't claim they replicate the original.
4. Prefer clean, runnable code over stubs with `TODO` that break builds. Use mocks/fakes behind interfaces where services are pending.
5. Use **feature-first** modules, Riverpod providers for state, `go_router` for navigation, repository interfaces for data, immutable/domain-oriented models.
6. Keep secrets out of source control. AI/background-removal provider keys live only on the server. A public Supabase anon/publishable key can be used in a client only alongside correct RLS and policies.
7. Maintain accessibility: labels for icons, accessible hit targets, readable text, safe areas, screen reader labels, and error/empty/loading states.
8. Add/adjust tests for every completed behavior; run formatting, `flutter analyze`, `flutter test`. Report any unrun tests explicitly.
9. Do not add unnecessary packages, unrequested app-wide refactors, or speculative production infrastructure.
10. Create original or permissively licensed placeholder imagery. The screenshots are **visual reference only** and must not become production image assets.

## Agent execution contract

For each assigned task:

1. Restate target task ID and files likely to change.
2. Inspect current repository; don't assume it is empty after the first task.
3. Implement minimal vertical slice, including error/empty states as applicable.
4. Run `dart format .`, `flutter analyze`, `flutter test` (or explain why an unavailable toolchain prevents this).
5. End with:
   - files created/modified,
   - behavior implemented,
   - commands run and results,
   - screenshots/manual QA needed,
   - unresolved items and exact next task ID.

## Hard boundaries

- Never call an LLM/vision API directly from the Flutter client with a secret.
- Never store unrelated user's wardrobe data under an unscoped query; enforce ownership on **server and database**, not just client filtering.
- Never claim weather information for forecast dates outside the provider's available horizon.
- Never silently overwrite user-edited clothing labels or planned outfits when regenerating.
- Never mark a clothing item successfully processed without a completed media artifact and user confirmation.
- For recommendations, **only use wardrobe pieces actually available to the user**, unless showing a clearly labeled shopping suggestion (shopping is out of MVP).
- Do not assume gender/hijab preference based on appearance. User selects style and coverage preferences.

## Commands

```bash
flutter doctor
flutter pub get
dart format .
flutter analyze
flutter test
flutter run
```

For a new repo, create the Flutter scaffold with a safe project identifier (e.g. `flutter create --org com.example ai_wardrobe_app`) and preserve/merge the docs into the root. If the repository already contains Flutter code, **do not recreate it**.

## Priority order when specs conflict

1. Latest explicit user instruction
2. Product behaviors in `docs/01_PRODUCT_SPEC.md`
3. Implementable functional requirements in `docs/02_SCREEN_SPECS.md`
4. Design tokens and screenshot visual reference
5. Agent implementation discretion

## Task-specific shortcuts

- Start here: `prompts/01_BOOTSTRAP_UI.md`.
- Wardrobe features: `prompts/02_WARDROBE_LOCAL.md`.
- Backend integration: `prompts/03_SUPABASE.md`.
- Outfit suggestions: `prompts/04_RECOMMENDATIONS.md`.
- Camera and AI pipeline: `prompts/05_IMAGE_PROCESSING.md`.


## Codex Orchestration Policy

Goal: Build Vest AI efficiently with limited usage.

### Delegation
- Main agent owns planning, integration and final validation.
- Maximum 2 concurrent subagents.
- Use a single agent for small or dependent tasks.
- Spawn subagents only for independent, bounded work.
- Never let two agents edit the same file.
- Do not create nested subagents without approval.

### Task execution
- Read only the relevant docs and source files.
- Each task must specify scope, files and acceptance criteria.
- Prefer existing packages and project patterns.
- Make the smallest change that satisfies the task.
- Do not refactor unrelated code.
- Do not install dependencies without justification.

### Usage efficiency
- Avoid repeatedly reading the whole repository.
- Avoid verbose explanations and duplicate analysis.
- Stop after 2 failed repair attempts and report the blocker.
- Do not repeatedly run the complete test suite.
- Keep agent handoffs concise.

### Completion contract
Return only:
1. Files changed
2. Implementation summary
3. Tests run and results
4. Blockers or unresolved issues

### Integration
- The main agent reviews all changes.
- Run flutter analyze and relevant tests.
- Update the task status after verification.
- After verifying each task, remove disposable project-local build output, test caches, and temporary files. Check each target before deletion. Preserve requested deliverables, source, user files, local configuration, and shared SDK or dependency caches.
- The main agent publishes every completed project update to this app's GitHub repository on `origin`. After verification, review the diff, stage only the task's files, commit with a descriptive message, and push the current branch before reporting completion.
- Verify that the remote branch contains the commit and include its GitHub link in the completion report. If the push fails, preserve the local commit and report the blocker. Never force-push.
- Do not continue automatically to the next phase.
