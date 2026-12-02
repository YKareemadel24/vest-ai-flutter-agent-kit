# 04 — Technical Architecture

## Principles

- Single Flutter app, feature-first UI, testable business rules, isolated service adapters.
- **Mock-first:** all four reference screens run without Supabase, AI, or weather credentials.
- **Server-side sensitive integrations:** background removal and vision/LLM calls through Edge Functions or a later custom backend.
- Strong domain models; repositories return `Result`/typed failures rather than throwing uncontrolled exceptions into widgets.
- Avoid building a generic Clean Architecture framework for its own sake; keep boundaries small and explicit.

## Target tree

```text
lib/
  main.dart
  app/
    app.dart
    router.dart
    bootstrap.dart
  core/
    design_system/{colors.dart,typography.dart,spacing.dart,theme.dart}
    errors/{app_failure.dart,result.dart}
    widgets/{app_shell.dart,primary_button.dart,empty_state.dart}
    utilities/{date_only.dart,temperature.dart}
  features/
    home/{presentation/,application/}
    calendar/{presentation/,application/,domain/}
    wardrobe/{presentation/,application/,domain/,data/}
    clothing_intake/{presentation/,application/,domain/,data/}
    outfits/{presentation/,application/,domain/,data/}
    recommendations/{application/,domain/,data/}
    weather/{domain/,data/}
    preferences/{presentation/,application/,domain/,data/}
    auth/{presentation/,application/,data/}
  data/
    mock/{mock_wardrobe_repository.dart,mock_outfit_repository.dart,mock_weather_repository.dart}
    supabase/{supabase_client_provider.dart}
assets/
  demo/  # ONLY original/permissive placeholders, no reference screenshots
supabase/
  migrations/
  functions/
test/
  core/
  features/
integration_test/
```

Optional folders should only be created when needed; do not make empty scaffolding for every proposed feature in Phase 0.

## Dependency direction

`Presentation widgets → Riverpod controllers/providers → domain use cases (where useful) → repository interface → mock/Supabase implementation`.

- Widgets never make raw HTTP requests or write database rows.
- Models know nothing about Flutter widgets or remote SDKs.
- API DTOs are validated and mapped to domain models at the boundary.
- Domain recommendation rules are **pure Dart** and deterministic under same input.

## Suggested Dart models

```dart
enum ClothingCategory { top, bottom, footwear, outerwear, dress, accessory, headwear }
enum OutfitSource { manual, ruleEngine, aiAssisted }
enum StyleTag { casual, smartCasual, formal, sporty, streetwear }

class ClothingItem {
  final String id;
  final String userId;
  final String name;
  final ClothingCategory category;
  final String? subcategory;
  final String imagePath;
  final String primaryColorHex;
  final List<String> colorHexes;
  final Set<StyleTag> styles;
  final Set<String> seasons;
  final Set<String> coverageTags;
  final int wearCount; // projection or calculated; not authoritative writable field
  const ClothingItem({/* fields */});
}
```

Define `Outfit` as a set of `OutfitPiece(slot, itemId)`, not rigid top/bottom/shoes fields: modest dress layers, accessories and diverse outfit structures require flexible slots.

## Repositories (interfaces, not SDK-specific)

```dart
abstract interface class WardrobeRepository {
  Future<List<ClothingItem>> listItems({WardrobeFilter filter});
  Future<ClothingItem> createItem(ClothingDraft draft);
  Future<ClothingItem> updateItem(ClothingItem item);
  Future<void> deleteItem(String itemId);
}

abstract interface class OutfitRepository {
  Future<Outfit?> forDate(DateTime localDate);
  Future<void> saveOutfit(Outfit outfit);
  Future<void> scheduleOutfit(String outfitId, DateTime localDate);
}

abstract interface class WeatherRepository {
  Future<WeatherForecast?> forLocalDate(DateTime localDate, City city);
}
```

Use calendar-only dates as `YYYY-MM-DD` strings or a dedicated date-only value object at storage/API boundaries; don't convert arbitrary local midnight to UTC and shift the day.

## Navigation

Use go_router with a `StatefulShellRoute` for Home/Calendar/Wardrobe; push Add as a full screen route. An Add icon in the shell may navigate to `/add` instead of retaining a fourth stateful tab. This resolves reference inconsistency without duplicate tab stacks.

## Environments

- `demo`: default mock repositories, no secrets and no auth required.
- `dev`: development Supabase project + separate provider configurations.
- `prod`: production project, protected functions and tested migrations.

Use `--dart-define` or secure CI injection for nonsecret config. Never commit server secret keys or `.env` with production tokens. Reject a missing production configuration gracefully.

## Operational flow

```text
Flutter UI
   ↓ Riverpod controller
Repository interface ← Mock adapter (Phase 0)
   ↓
Supabase Postgres/Auth/Storage (later)
   ↓ authenticated Edge Functions
Weather / image background removal / vision inference
   ↓ normalized domain metadata
Rules Engine (pure Dart for MVP; optional server engine later)
```

## Build order

1. Demo UI and routing.
2. Local CRUD + outfit builder/calendar.
3. Persistence/auth + RLS.
4. Weather and explainable deterministic ranking.
5. Media pipeline and optional AI classification.
6. Polish, analytics consent, release quality.
