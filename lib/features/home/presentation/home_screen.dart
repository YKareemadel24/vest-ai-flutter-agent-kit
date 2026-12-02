import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme.dart';
import '../../../core/widgets.dart';
import '../../../data/demo.dart';
import '../../../data/local_wardrobe.dart';
import '../../../data/wardrobe_providers.dart';
import '../../calendar/presentation/calendar_screen.dart';
import '../../auth/cloud_account.dart';
import '../../outfits/presentation/outfit_details_screen.dart';
import '../../weather/wardrobe_weather.dart';
import '../../weather/style_preferences.dart';
import '../../recommendations/outfit_engine.dart';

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

    final material = MaterialLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final temperature = ref.watch(cloudAccountProvider) == null
        ? sampleTemperature(selected)
        : null;
    final dates = List.generate(
      7,
      (i) => DateTime(today.year, today.month, today.day + i),
    );
    return Scaffold(
      appBar: AppBar(
        centerTitle: false,
        title: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.checkroom_outlined, color: AppColors.primary),
            SizedBox(width: 6),
            Flexible(child: Text('AI Wardrobe')),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Suggest an outfit',
            icon: const Icon(Icons.auto_awesome_outlined),
            onPressed: saving || prefs.isLoading
                ? null
                : () {
                    final current = options.indexWhere(
                      (choice) => choice.outfit.id == suggestion?.outfit.id,
                    );
                    setState(() {
                      showingSuggestion = true;
                      if (options.isNotEmpty) {
                        previewId =
                            options[(current + 1) % options.length].outfit.id;
                      }
                    });
                  },
          ),
          IconButton(
            tooltip: 'Settings',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => context.push('/settings'),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 660),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final previewHeight = (constraints.maxHeight - 272).clamp(
                  170.0,
                  420.0,
                );
                return ListView(
                  padding: const EdgeInsetsDirectional.fromSTEB(20, 16, 20, 20),
                  children: [
                    Text(
                      showingSuggestion
                          ? 'Suggested outfit'
                          : selected == today
                          ? "Today's Outfit"
                          : "Outfit for ${material.formatShortMonthDay(selected)}",
                      style: text.titleLarge,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      weather != null
                          ? '${city!.label} · ${weather.low.round()}–${weather.high.round()}°C · Open-Meteo'
                          : city != null && forecast?.isLoading == true
                          ? 'Loading forecast…'
                          : stale
                          ? 'Forecast expired · weather unavailable'
                          : city != null ||
                                showingSuggestion ||
                                temperature == null
                          ? 'Forecast unavailable'
                          : 'Demo weather · $temperature°C',
                      style: text.bodyMedium?.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 16),
                    if (items.isNotEmpty && outfit != null) ...[
                      SizedBox(
                        height: previewHeight,
                        child: Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 192),
                            child: Semantics(
                              label: outfit.name,
                              child: OutfitPreview(items: items),
                            ),
                          ),
                        ),
                      ),
                      Align(
                        child: TextButton.icon(
                          onPressed: saving
                              ? null
                              : () {
                                  if (suggestion != null) {
                                    details(suggestion, items);
                                  } else {
                                    context.push('/outfits/${outfit.id}');
                                  }
                                },
                          label: const Text('View Outfit Details'),
                          iconAlignment: IconAlignment.end,
                          icon: const Icon(Icons.chevron_right, size: 16),
                        ),
                      ),
                    ] else
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 24),
                        child: wardrobe.isEmpty
                            ? EmptyState(
                                title: 'Your wardrobe is empty',
                                message: 'Add your first item to get started.',
                                actionLabel: 'Add clothing',
                                onAction: () => context.push('/add'),
                              )
                            : EmptyState(
                                title: showingSuggestion
                                    ? 'No eligible outfit'
                                    : 'No outfit planned',
                                message: showingSuggestion ? choices.message : 'Build a suggestion from your wardrobe for this date.',
                                actionLabel: showingSuggestion
                                    ? 'Add clothing'
                                    : 'Suggest an outfit',
                                onAction: showingSuggestion
                                    ? () => context.push('/add')
                                    : () => setState(
                                        () => showingSuggestion = true,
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
                    const SizedBox(height: 8),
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
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          for (final date in dates)
                            Padding(
                              padding: const EdgeInsetsDirectional.only(end: 8),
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
        ),
      ),
    );
  }
}
