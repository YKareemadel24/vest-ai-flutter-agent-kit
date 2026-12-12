import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme.dart';
import '../../../core/widgets.dart';
import '../../../data/demo.dart' show ClothingItem, Outfit;
import '../../../data/local_wardrobe.dart';
import '../../../data/wardrobe_providers.dart';
import '../../outfits/presentation/outfit_details_screen.dart';
import '../../weather/wardrobe_weather.dart';

class DayPlanScreen extends ConsumerStatefulWidget {
  const DayPlanScreen({super.key, required this.date});
  final DateTime date;

  @override
  ConsumerState<DayPlanScreen> createState() => _DayPlanScreenState();
}

class _DayPlanScreenState extends ConsumerState<DayPlanScreen> {
  bool _busy = false;

  Future<void> _choose(List<Outfit> outfits, Outfit? current) async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      builder: (context) => ListView(
        shrinkWrap: true,
        children: [
          for (final outfit in outfits)
            ListTile(
              title: Text(outfit.name),
              onTap: () => Navigator.pop(context, outfit.id),
            ),
        ],
      ),
    );
    if (choice != null && mounted) await _assign(choice, current);
  }

  Future<void> _assign(String? id, Outfit? current) async {
    if (_busy || id == current?.id) return;
    setState(() => _busy = true);
    try {
      if (current != null) {
        final action = id == null ? 'Remove' : 'Replace';
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (dialog) => AlertDialog(
            title: Text('$action scheduled outfit?'),
            content: Text('“${current.name}” will be removed from this date.'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialog),
                child: const Text('Cancel'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(dialog, true),
                child: Text(action),
              ),
            ],
          ),
        );
        if (!mounted || confirmed != true) return;
      }
      await ref
          .read(localRepositoryProvider)
          .requireValue
          .schedule(widget.date, id, expected: current?.id);
    } catch (error) {
      if (mounted) showSaveError(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.vestColors;
    final text = Theme.of(context).textTheme;
    final repository = ref.watch(outfitRepositoryProvider);
    final wardrobe = ref.watch(wardrobeProvider);
    final current = repository.forDate(widget.date);
    final currentPieces =
        current?.availablePieces(wardrobe) ?? <ClothingItem>[];
    final city = ref.watch(weatherCityProvider).value;
    final forecast = city == null ? null : ref.watch(forecastProvider(city));
    final stale =
        city != null && ref.watch(staleForecastProvider(city)).value == true;
    final weather = forecast?.asData?.value[localDay(widget.date)];
    final choices = repository.outfits
        .where((outfit) => outfit.id != current?.id)
        .toList();

    return Scaffold(
      backgroundColor: colors.background,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(12, 8, 12, 8),
                  child: Row(
                    children: [
                      CircleIconButton(
                        icon: Icons.arrow_back,
                        tooltip: 'Back',
                        onPressed: () => context.canPop()
                            ? context.pop()
                            : context.go('/calendar'),
                      ),
                      Expanded(
                        child: Text(
                          'Outfit Plan',
                          textAlign: TextAlign.center,
                          style: text.titleLarge,
                        ),
                      ),
                      const SizedBox(width: 48),
                    ],
                  ),
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsetsDirectional.fromSTEB(
                      18,
                      8,
                      18,
                      24,
                    ),
                    children: [
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                MaterialLocalizations.of(context)
                                    .formatFullDate(widget.date),
                                style: text.titleLarge,
                              ),
                              const SizedBox(height: 4),
                              Text(
                                weather == null
                                    ? (forecast?.isLoading == true
                                          ? 'Loading forecast…'
                                          : stale
                                          ? 'Forecast expired · weather unavailable'
                                          : 'Forecast unavailable')
                                    : '${weather.low.round()}–${weather.high.round()}°C · Open-Meteo',
                                style: text.bodySmall?.copyWith(
                                  color: colors.primary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Card(
                        child: current == null
                            ? Padding(
                                padding: const EdgeInsets.all(20),
                                child: Text(
                                  'No outfit planned.',
                                  style: text.bodyMedium,
                                ),
                              )
                            : InkWell(
                                borderRadius: BorderRadius.circular(20),
                                onTap: () => context.push(
                                  '/outfits/${current.id}?date=${localDay(widget.date)}',
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.all(14),
                                  child: Row(
                                    children: [
                                      if (currentPieces.isNotEmpty)
                                        Container(
                                          width: 64,
                                          height: 76,
                                          padding: const EdgeInsets.all(4),
                                          decoration: BoxDecoration(
                                            color: colors.stageYellow,
                                            borderRadius: BorderRadius.circular(
                                              14,
                                            ),
                                          ),
                                          child: OutfitPreview(
                                            items: currentPieces,
                                          ),
                                        ),
                                      if (currentPieces.isNotEmpty)
                                        const SizedBox(width: 14),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              current.name,
                                              style: text.titleMedium,
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              'View outfit details',
                                              style: text.bodySmall,
                                            ),
                                          ],
                                        ),
                                      ),
                                      const Icon(Icons.chevron_right),
                                    ],
                                  ),
                                ),
                              ),
                      ),
                      const SizedBox(height: 18),
                      if (choices.isNotEmpty)
                        PrimaryButton(
                          label: current == null
                              ? 'Choose saved outfit'
                              : 'Change outfit',
                          onPressed: _busy
                              ? null
                              : () => _choose(choices, current),
                        ),
                      const SizedBox(height: 8),
                      OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          backgroundColor: colors.surface,
                          minimumSize: const Size(48, 50),
                        ),
                        onPressed: _busy
                            ? null
                            : () async {
                                final id = await context.push<String>(
                                  '/outfits/build',
                                );
                                if (mounted && id != null) {
                                  await _assign(id, current);
                                }
                              },
                        child: const Text('Build new outfit'),
                      ),
                      if (current != null) ...[
                        const SizedBox(height: 6),
                        TextButton(
                          onPressed: _busy
                              ? null
                              : () => _assign(null, current),
                          child: const Text('Remove from date'),
                        ),
                      ],
                    ],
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
