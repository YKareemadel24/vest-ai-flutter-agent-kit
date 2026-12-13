import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme.dart';
import '../../../core/widgets.dart';
import '../../../data/demo.dart';
import '../../../data/local_wardrobe.dart';
import '../../../data/wardrobe_providers.dart';
import '../../auth/cloud_account.dart';
import '../../calendar/presentation/calendar_screen.dart';
import '../../outfits/presentation/outfit_details_screen.dart';
import '../../recommendations/outfit_engine.dart';
import '../../weather/style_preferences.dart';
import '../../weather/wardrobe_weather.dart';

/// The reason that explains how a suggestion suits the forecast, if it has one.
String? weatherReason(OutfitSuggestion suggestion) {
  const codes = {
    OutfitReason.weatherWarm,
    OutfitReason.weatherLight,
    OutfitReason.seasonGap,
  };
  final index = suggestion.reasonCodes.indexWhere(codes.contains);
  return index < 0 ? null : suggestion.reasons[index];
}

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  DateTime? selectedDate;
  DateTime get selected => selectedDate ?? ref.read(wardrobeTodayProvider);
  String? previewId;
  final pinned = <String>{}, excluded = <String>{};
  bool showingSuggestion = false;
  bool saving = false;

  void _cycleSuggestion(
    List<OutfitSuggestion> options,
    OutfitSuggestion? currentSuggestion,
  ) {
    final current = options.indexWhere(
      (choice) => choice.outfit.id == currentSuggestion?.outfit.id,
    );
    setState(() {
      showingSuggestion = true;
      if (options.isNotEmpty) {
        previewId = options[(current + 1) % options.length].outfit.id;
      }
    });
  }

  Future<void> _toggleFavorite(
    Outfit? currentOutfit,
    OutfitSuggestion? suggestion,
  ) async {
    if (saving || currentOutfit == null) return;
    setState(() => saving = true);
    try {
      final repo = ref.read(localRepositoryProvider).requireValue;
      if (showingSuggestion && suggestion != null) {
        final snapshot = ref.read(wardrobeSnapshotProvider).requireValue;
        final resolved = snapshot.resolveSuggestion(suggestion.outfit);
        if (snapshot.byId(resolved.id) == null) {
          await repo.saveOutfit(resolved.copyWith(isFavorite: true));
        } else if (!resolved.isFavorite) {
          await repo.toggleFavoriteOutfit(resolved.id);
        }
        if (mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(const SnackBar(content: Text('Saved to Favorites')));
        }
      } else {
        await repo.toggleFavoriteOutfit(currentOutfit.id);
      }
    } catch (error) {
      if (mounted) showSaveError(context, error);
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<void> details(
    OutfitSuggestion suggestion,
    List<ClothingItem> items,
  ) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheet) => ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            suggestion.outfit.name,
            style: Theme.of(sheet).textTheme.titleLarge,
          ),
          Text('Why it matches', style: Theme.of(sheet).textTheme.titleMedium),
          for (final reason in suggestion.reasons) Text(reason),
          for (final item in items)
            ListTile(
              leading: SizedBox(
                width: 40,
                height: 48,
                child: GarmentImage(item: item),
              ),
              title: Text(item.name),
              subtitle: Text(item.category),
              trailing: Wrap(
                children: [
                  IconButton(
                    tooltip: pinned.contains(item.id)
                        ? 'Unpin ${item.name}'
                        : 'Pin ${item.name}',
                    icon: Icon(
                      pinned.contains(item.id)
                          ? Icons.push_pin
                          : Icons.push_pin_outlined,
                    ),
                    onPressed: () => Navigator.pop(sheet, 'pin:${item.id}'),
                  ),
                  IconButton(
                    tooltip: 'Swap ${item.name}',
                    icon: const Icon(Icons.swap_horiz),
                    onPressed: () => Navigator.pop(sheet, 'swap:${item.id}'),
                  ),
                ],
              ),
            ),
          FilledButton(
            onPressed: () => Navigator.pop(sheet, 'save'),
            child: const Text('Save outfit'),
          ),
        ],
      ),
    );
    if (!mounted || action == null) return;
    if (action == 'save') {
      if (saving) return;
      setState(() => saving = true);
      try {
        final snapshot = ref.read(wardrobeSnapshotProvider).requireValue;
        final outfit = snapshot.resolveSuggestion(suggestion.outfit);
        if (snapshot.byId(outfit.id) == null) {
          await ref
              .read(localRepositoryProvider)
              .requireValue
              .saveOutfit(outfit);
        }
        if (mounted) context.push('/outfits/${outfit.id}');
      } catch (error) {
        if (mounted) showSaveError(context, error);
      } finally {
        if (mounted) setState(() => saving = false);
      }
      return;
    }
    final id = action.substring(action.indexOf(':') + 1);
    setState(() {
      if (action.startsWith('pin:')) {
        if (!pinned.remove(id)) pinned.add(id);
      } else {
        pinned.addAll(
          items.where((item) => item.id != id).map((item) => item.id),
        );
        pinned.remove(id);
        excluded.add(id);
      }
      previewId = null;
    });
  }

  void openCalendar() {
    ref.read(calendarDateProvider.notifier).select(selected);
    context.go('/calendar');
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.vestColors;
    final today = ref.watch(wardrobeTodayProvider);
    final wardrobe = ref.watch(wardrobeProvider);
    final repository = ref.watch(outfitRepositoryProvider);
    final snapshot = ref.watch(wardrobeSnapshotProvider).requireValue;
    final city = ref.watch(weatherCityProvider).value;
    final forecast = city == null ? null : ref.watch(forecastProvider(city));
    final stale =
        city != null && ref.watch(staleForecastProvider(city)).value == true;
    final weather = forecast?.asData?.value[localDay(selected)];
    final prefs = ref.watch(stylePreferencesProvider);
    final choices = prefs.asData == null
        ? (
            options: <OutfitSuggestion>[],
            message: prefs.hasError
                ? 'Style preferences unavailable.'
                : 'Loading style preferences…',
          )
        : snapshot.suggestions(
            selected,
            weather: weather,
            preferences: prefs.requireValue,
            pinned: pinned,
            excluded: excluded,
          );
    final options = choices.options;
    final suggestion = showingSuggestion
        ? options.where((entry) => entry.outfit.id == previewId).firstOrNull ??
              options.firstOrNull
        : null;
    final outfit = !showingSuggestion
        ? repository.forDate(selected)
        : suggestion?.outfit;
    final items = outfit?.availablePieces(wardrobe) ?? <ClothingItem>[];
    final hasFavorites = snapshot.favoriteOutfits.isNotEmpty;
    final resolvedSaved = outfit == null
        ? null
        : snapshot.byId(snapshot.resolveSuggestion(outfit).id);
    final isCurrentFavorite =
        resolvedSaved?.isFavorite ?? outfit?.isFavorite ?? false;
    final weatherLine = suggestion == null ? null : weatherReason(suggestion);

    final material = MaterialLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final temperature = ref.watch(cloudAccountProvider) == null
        ? sampleTemperature(selected)
        : null;
    final dates = List.generate(
      7,
      (i) => DateTime(today.year, today.month, today.day + i),
    );
    final weatherSubtitle = weather != null
        ? '${city!.label} · ${weather.low.round()}–${weather.high.round()}°C · Open-Meteo'
        : city != null && forecast?.isLoading == true
        ? 'Loading forecast…'
        : stale
        ? 'Forecast expired · weather unavailable'
        : city != null || showingSuggestion || temperature == null
        ? 'Forecast unavailable'
        : 'Demo weather · $temperature°C';

    return Scaffold(
      backgroundColor: colors.background,
      body: SafeArea(
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 660),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(18, 8, 12, 4),
                  child: Row(
                    children: [
                      Image.asset(
                        'assets/vest_mark.png',
                        height: 26,
                        width: 26,
                        errorBuilder: (_, _, _) => Icon(
                          Icons.checkroom_outlined,
                          color: colors.primary,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          'Vest AI',
                          overflow: TextOverflow.ellipsis,
                          style: text.titleLarge,
                        ),
                      ),
                      const Spacer(),
                      CircleIconButton(
                        icon: hasFavorites
                            ? Icons.favorite
                            : Icons.favorite_border,
                        iconColor: hasFavorites
                            ? colors.favoriteRed
                            : colors.inkWarm,
                        tooltip: 'Favorites',
                        onPressed: () => context.push('/favorites'),
                      ),
                      CircleIconButton(
                        icon: Icons.auto_awesome_outlined,
                        tooltip: 'Suggest an outfit',
                        onPressed: saving || prefs.isLoading
                            ? null
                            : () => _cycleSuggestion(options, suggestion),
                      ),
                      CircleIconButton(
                        icon: Icons.settings_outlined,
                        tooltip: 'Settings',
                        onPressed: () => context.push('/settings'),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final previewHeight = (constraints.maxHeight - 290).clamp(
                        130.0,
                        330.0,
                      );
                      return ListView(
                        padding: const EdgeInsetsDirectional.fromSTEB(
                          18,
                          6,
                          18,
                          20,
                        ),
                        children: [
                          Container(
                            padding: const EdgeInsets.all(18),
                            decoration: BoxDecoration(
                              color: colors.surface,
                              borderRadius: BorderRadius.circular(24),
                              border: Border.all(color: colors.borderSoft),
                              boxShadow: [
                                BoxShadow(
                                  color: colors.inkWarm.withValues(alpha: 0.05),
                                  blurRadius: 16,
                                  offset: const Offset(0, 6),
                                ),
                              ],
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            showingSuggestion
                                                ? 'Suggested outfit'
                                                : selected == today
                                                ? "Today's Outfit"
                                                : "Outfit for ${material.formatShortMonthDay(selected)}",
                                            style: text.titleLarge,
                                          ),
                                          if (outfit != null) ...[
                                            const SizedBox(height: 2),
                                            Text(
                                              outfit.style,
                                              style: text.bodySmall?.copyWith(
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                          ],
                                          const SizedBox(height: 2),
                                          Text(
                                            weatherSubtitle,
                                            style: text.bodySmall?.copyWith(
                                              color: colors.primary,
                                            ),
                                          ),
                                          if (weatherLine
                                              case final reason?) ...[
                                            const SizedBox(height: 4),
                                            Text(
                                              reason,
                                              maxLines: 3,
                                              overflow: TextOverflow.ellipsis,
                                              style: text.bodySmall?.copyWith(
                                                color: colors.textSecondary,
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                    if (items.isNotEmpty && outfit != null)
                                      IconButton(
                                        tooltip: isCurrentFavorite
                                            ? 'Remove from favorites'
                                            : 'Favorite outfit',
                                        onPressed: saving
                                            ? null
                                            : () => _toggleFavorite(
                                                outfit,
                                                suggestion,
                                              ),
                                        icon: Icon(
                                          isCurrentFavorite
                                              ? Icons.favorite
                                              : Icons.favorite_border,
                                          color: isCurrentFavorite
                                              ? colors.favoriteRed
                                              : colors.textSecondary,
                                        ),
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 12),
                                if (items.isNotEmpty && outfit != null) ...[
                                  SizedBox(
                                    height: previewHeight,
                                    child: Stack(
                                      alignment: Alignment.center,
                                      children: [
                                        ConstrainedBox(
                                          constraints: const BoxConstraints(
                                            maxWidth: 220,
                                          ),
                                          child: Semantics(
                                            label: outfit.name,
                                            child: OutfitPreview(items: items),
                                          ),
                                        ),
                                        if (options.isNotEmpty)
                                          Positioned.directional(
                                            textDirection: Directionality.of(
                                              context,
                                            ),
                                            end: 0,
                                            child: CircleIconButton(
                                              icon: Icons.chevron_right,
                                              tooltip: 'Next outfit',
                                              onPressed:
                                                  saving || prefs.isLoading
                                                  ? null
                                                  : () => _cycleSuggestion(
                                                      options,
                                                      suggestion,
                                                    ),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Align(
                                    child: TextButton.icon(
                                      onPressed: saving
                                          ? null
                                          : () {
                                              if (suggestion != null) {
                                                details(suggestion, items);
                                              } else {
                                                context.push(
                                                  '/outfits/${outfit.id}?date=${localDay(selected)}',
                                                );
                                              }
                                            },
                                      label: const Text('View Outfit Details'),
                                      iconAlignment: IconAlignment.end,
                                      icon: const Icon(
                                        Icons.chevron_right,
                                        size: 16,
                                      ),
                                    ),
                                  ),
                                ] else
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 24,
                                    ),
                                    child: wardrobe.isEmpty
                                        ? EmptyState(
                                            title: 'Your wardrobe is empty',
                                            message: 'Add your first item to get started.',
                                            actionLabel: 'Add clothing',
                                            onAction: () =>
                                                context.push('/add'),
                                          )
                                        : EmptyState(
                                            title: showingSuggestion
                                                ? 'No eligible outfit'
                                                : 'No outfit planned',
                                            message: showingSuggestion
                                                ? choices.message
                                                : 'Build a suggestion from your wardrobe for this date.',
                                            actionLabel: showingSuggestion
                                                ? 'Add clothing'
                                                : 'Suggest an outfit',
                                            onAction: showingSuggestion
                                                ? () => context.push('/add')
                                                : () => setState(
                                                    () => showingSuggestion =
                                                        true,
                                                  ),
                                          ),
                                  ),
                                if (showingSuggestion &&
                                    (pinned.isNotEmpty || excluded.isNotEmpty))
                                  TextButton(
                                    onPressed: () => setState(() {
                                      pinned.clear();
                                      excluded.clear();
                                      previewId = null;
                                    }),
                                    child: const Text('Clear pins and swaps'),
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 14),
                          OverflowBar(
                            alignment: MainAxisAlignment.spaceBetween,
                            overflowAlignment: OverflowBarAlignment.start,
                            children: [
                              Text('Upcoming Week', style: text.titleMedium),
                              TextButton.icon(
                                onPressed: openCalendar,
                                label: const Text('View Full Calendar'),
                                iconAlignment: IconAlignment.end,
                                icon: const Icon(Icons.chevron_right, size: 16),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: [
                                for (final date in dates)
                                  Padding(
                                    padding: const EdgeInsetsDirectional.only(
                                      end: 8,
                                    ),
                                    child: DatePill(
                                      date: date,
                                      selected: date == selected,
                                      planned:
                                          repository
                                              .forDate(date)
                                              ?.availablePieces(wardrobe)
                                              .isNotEmpty ??
                                          false,
                                      onTap: () => setState(() {
                                        selectedDate = date;
                                        showingSuggestion = false;
                                        pinned.clear();
                                        excluded.clear();
                                        previewId = null;
                                      }),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
