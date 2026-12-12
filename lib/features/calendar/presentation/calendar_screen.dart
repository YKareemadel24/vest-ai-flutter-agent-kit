import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme.dart';
import '../../../core/widgets.dart';
import '../../../data/local_wardrobe.dart';
import '../../../data/wardrobe_providers.dart';
import '../../outfits/domain/outfit.dart';
import '../../outfits/presentation/outfit_details_screen.dart';
import '../../wardrobe/domain/wardrobe.dart';
import '../../weather/style_preferences.dart';
import '../../weather/wardrobe_weather.dart';

final calendarDateProvider = NotifierProvider<CalendarDate, DateTime>(
  CalendarDate.new,
);

class CalendarDate extends Notifier<DateTime> {
  @override
  DateTime build() => ref.watch(wardrobeTodayProvider);

  void select(DateTime date) => state = DateUtils.dateOnly(date);

  void moveMonth(int delta) {
    final target = DateTime(state.year, state.month + delta);
    final lastDay = DateUtils.getDaysInMonth(target.year, target.month);
    select(DateTime(target.year, target.month, state.day.clamp(1, lastDay)));
  }
}

class CalendarScreen extends ConsumerStatefulWidget {
  const CalendarScreen({super.key});

  @override
  ConsumerState<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends ConsumerState<CalendarScreen> {
  bool _planning = false;

  Future<void> _fillDates(DateTime start) async {
    setState(() => _planning = true);
    try {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: const Text('Fill 10 days?'),
          content: Text(
            'Starting ${MaterialLocalizations.of(dialog).formatFullDate(start)}, '
            'Your wardrobe pieces will be combined for open dates. Existing plans stay in place.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialog, true),
              child: const Text('Fill open dates'),
            ),
          ],
        ),
      );
      if (!mounted || confirmed != true) return;
      final city = ref.read(weatherCityProvider).value;
      final weather = city == null
          ? null
          : await ref
                .read(forecastProvider(city).future)
                .catchError((Object error) => <String, OutfitWeather>{});
      if (!mounted) return;
      final preferences = await ref.read(stylePreferencesProvider.future);
      if (!mounted) return;
      final filled = await ref
          .read(localRepositoryProvider)
          .requireValue
          .fillOpenDays(start, weather ?? const {}, preferences: preferences);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            filled == 0
                ? 'No open dates could be filled.'
                : 'Outfits added to $filled ${filled == 1 ? 'date' : 'dates'}.',
          ),
        ),
      );
    } catch (error) {
      if (mounted) showSaveError(context, error);
    } finally {
      if (mounted) setState(() => _planning = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.vestColors;
    final selected = ref.watch(calendarDateProvider);
    final controller = ref.read(calendarDateProvider.notifier);
    final wardrobe = ref.watch(wardrobeProvider);
    final repository = ref.watch(outfitRepositoryProvider);
    final city = ref.watch(weatherCityProvider).value;
    if (city != null) ref.watch(forecastProvider(city));
    final material = MaterialLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final firstColumn = DateTime(selected.year, selected.month).weekday % 7;
    final days = DateUtils.getDaysInMonth(selected.year, selected.month);
    final rows = ((firstColumn + days) / 7).ceil();

    return Scaffold(
      backgroundColor: colors.background,
      body: SafeArea(
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(12, 8, 12, 8),
              child: Column(
                children: [
                  Row(
                    children: [
                      const SizedBox(width: 48),
                      Expanded(
                        child: Text(
                          'Calendar',
                          textAlign: TextAlign.center,
                          style: text.titleLarge,
                        ),
                      ),
                      CircleIconButton(
                        icon: Icons.auto_awesome_outlined,
                        tooltip: 'Fill 10 days',
                        onPressed: _planning || wardrobe.isEmpty
                            ? null
                            : () => _fillDates(selected),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: colors.surface,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: colors.borderSoft),
                    ),
                    child: Row(
                      children: [
                        IconButton(
                          tooltip: 'Previous month',
                          onPressed: () => controller.moveMonth(-1),
                          icon: const Icon(Icons.chevron_left),
                        ),
                        Expanded(
                          child: Text(
                            material.formatMonthYear(selected),
                            textAlign: TextAlign.center,
                            style: text.titleMedium,
                          ),
                        ),
                        IconButton(
                          tooltip: 'Next month',
                          onPressed: () => controller.moveMonth(1),
                          icon: const Icon(Icons.chevron_right),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      for (final weekday in const [
                        'Sun',
                        'Mon',
                        'Tue',
                        'Wed',
                        'Thu',
                        'Fri',
                        'Sat',
                      ])
                        Expanded(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(weekday, style: text.labelMedium),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final height = (constraints.maxHeight / rows).clamp(
                          90.0,
                          116.0,
                        );
                        return GridView.builder(
                          key: ValueKey((selected.year, selected.month)),
                          gridDelegate:
                              SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: 7,
                                mainAxisExtent: height,
                                mainAxisSpacing: 4,
                                crossAxisSpacing: 4,
                              ),
                          itemCount: firstColumn + days,
                          itemBuilder: (context, index) {
                            if (index < firstColumn) {
                              return const SizedBox.shrink();
                            }
                            final date = DateTime(
                              selected.year,
                              selected.month,
                              1 + index - firstColumn,
                            );
                            final outfit = repository.forDate(date);
                            final items =
                                outfit?.availablePieces(wardrobe) ??
                                <ClothingItem>[];
                            final hasPlan = outfit != null && items.isNotEmpty;
                            final isSelected = selected == date;
                            final dateKey = localDay(date);
                            void onTap() {
                              controller.select(date);
                              context.push('/calendar/day?date=$dateKey');
                            }

                            return Semantics(
                              key: ValueKey('calendar-$dateKey'),
                              button: true,
                              selected: isSelected,
                              label:
                                  '${material.formatFullDate(date)}, ${hasPlan ? outfit.name : 'No outfit planned'}',
                              excludeSemantics: true,
                              onTap: onTap,
                              child: Material(
                                color: colors.surface,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                  side: BorderSide(
                                    color: isSelected
                                        ? colors.primary
                                        : colors.borderSoft,
                                    width: isSelected ? 1.5 : 1,
                                  ),
                                ),
                                child: InkWell(
                                  onTap: onTap,
                                  borderRadius: BorderRadius.circular(14),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 3,
                                      vertical: 4,
                                    ),
                                    child: Column(
                                      children: [
                                        Align(
                                          alignment:
                                              AlignmentDirectional.centerStart,
                                          child: DecoratedBox(
                                            decoration: BoxDecoration(
                                              color: isSelected
                                                  ? colors.primary
                                                  : Colors.transparent,
                                              shape: BoxShape.circle,
                                            ),
                                            child: Padding(
                                              padding: const EdgeInsets.all(4),
                                              child: Text(
                                                '${date.day}',
                                                style: text.labelMedium
                                                    ?.copyWith(
                                                      fontSize: 11,
                                                      color: isSelected
                                                          ? Colors.white
                                                          : colors.inkWarm,
                                                    ),
                                              ),
                                            ),
                                          ),
                                        ),
                                        Expanded(
                                          child: hasPlan
                                              ? OutfitPreview(items: items)
                                              : Center(
                                                  child: Icon(
                                                    Icons.add,
                                                    color: colors.textSecondary,
                                                    size: 15,
                                                  ),
                                                ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            );
                          },
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
