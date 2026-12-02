import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/widgets.dart';
import '../../../data/local_wardrobe.dart';
import '../../weather/wardrobe_weather.dart';
import '../../../data/demo.dart' show Outfit;
import '../../../data/wardrobe_providers.dart';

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
    final repository = ref.watch(outfitRepositoryProvider);
    final current = repository.forDate(widget.date);
    final city = ref.watch(weatherCityProvider).value;
    final forecast = city == null ? null : ref.watch(forecastProvider(city));
    final stale =
        city != null && ref.watch(staleForecastProvider(city)).value == true;
    final weather = forecast?.asData?.value[localDay(widget.date)];
    final choices = repository.outfits
        .where((outfit) => outfit.id != current?.id)
        .toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Outfit Plan')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 540),
            child: ListView(
              padding: const EdgeInsets.all(24),
              children: [
                Text(
                  MaterialLocalizations.of(context).formatFullDate(widget.date),
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                Text(
                  weather == null
                      ? (forecast?.isLoading == true
                            ? 'Loading forecast…'
                            : stale
                            ? 'Forecast expired · weather unavailable'
                            : 'Forecast unavailable')
                      : '${weather.low.round()}–${weather.high.round()}°C · Open-Meteo',
                ),
                const SizedBox(height: 12),
                if (current == null)
                  const Text('No outfit planned.')
                else
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(current.name),
                    subtitle: const Text('View outfit details'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => context.push('/outfits/${current.id}'),
                  ),
                const SizedBox(height: 16),
                if (choices.isNotEmpty)
                  PrimaryButton(
                    label: current == null
                        ? 'Choose saved outfit'
                        : 'Change outfit',
                    onPressed: _busy ? null : () => _choose(choices, current),
                  ),
                TextButton(
                  onPressed: _busy
                      ? null
                      : () async {
                          final id = await context.push<String>(
                            '/outfits/build',
                          );
                          if (mounted && id != null) await _assign(id, current);
                        },
                  child: const Text('Build new outfit'),
                ),
                if (current != null)
                  TextButton(
                    onPressed: _busy ? null : () => _assign(null, current),
                    child: const Text('Remove from date'),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
