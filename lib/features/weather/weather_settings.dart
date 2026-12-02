import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'wardrobe_weather.dart';
import 'style_settings.dart';

class WeatherSettings extends ConsumerStatefulWidget {
  const WeatherSettings({super.key});

  @override
  ConsumerState<WeatherSettings> createState() => _WeatherSettingsState();
}

class _WeatherSettingsState extends ConsumerState<WeatherSettings> {
  final _city = TextEditingController();
  List<WeatherCity> _results = const [];
  String? _message;
  bool _busy = false;

  @override
  void dispose() {
    _city.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    final name = _city.text.trim();
    if (_busy || name.length < 2) return;
    setState(() {
      _busy = true;
      _message = null;
      _results = const [];
    });
    try {
      final results = await ref.read(weatherRepositoryProvider).search(name);
      if (!mounted) return;
      setState(() {
        _results = results;
        _message = results.isEmpty ? 'No matching cities.' : null;
      });
    } catch (_) {
      if (mounted) {
        setState(() => _message = 'City search is unavailable. Try again.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save(WeatherCity? city) async {
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await saveWeatherCity(ref, city);
      if (!mounted) return;
      setState(() => _results = const []);
      _city.clear();
    } catch (_) {
      if (mounted) {
        setState(() => _message = 'Could not save the weather city.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final city = ref.watch(weatherCityProvider).value;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ListTile(
          leading: const Icon(Icons.cloud_outlined),
          title: const Text('Weather city'),
          subtitle: Text(city?.label ?? 'Choose a city for outfit forecasts.'),
          trailing: city == null
              ? null
              : IconButton(
                  tooltip: 'Remove weather city',
                  onPressed: _busy ? null : () => _save(null),
                  icon: const Icon(Icons.close),
                ),
        ),
        TextField(
          controller: _city,
          enabled: !_busy,
          maxLength: 100,
          textInputAction: TextInputAction.search,
          onSubmitted: (_) => _search(),
          onChanged: (_) {
            if (_results.isNotEmpty || _message != null) {
              setState(() {
                _results = const [];
                _message = null;
              });
            }
          },
          decoration: const InputDecoration(labelText: 'Search for a city'),
        ),
        TextButton(
          onPressed: _busy ? null : _search,
          child: const Text('Search cities'),
        ),
        if (_busy)
          const LinearProgressIndicator(
            semanticsLabel: 'Updating weather city',
          ),
        if (_message case final message?)
          Semantics(liveRegion: true, child: Text(message)),
        for (final result in _results)
          ListTile(
            title: Text(result.label),
            onTap: _busy ? null : () => _save(result),
          ),
        const Text('Forecasts provided by Open-Meteo.'),
        if (city != null)
          ref
              .watch(forecastReportProvider(city))
              .when(
                data: (report) => Text(
                  report.stale
                      ? 'Forecast is outdated. Outfit planning will use wardrobe preferences.'
                      : 'Forecast updated ${MaterialLocalizations.of(context).formatShortDate(report.fetchedAt.toLocal())}.',
                ),
                loading: () => const LinearProgressIndicator(
                  semanticsLabel: 'Checking forecast',
                ),
                error: (_, _) => TextButton(
                  onPressed: () => ref.invalidate(forecastReportProvider(city)),
                  child: const Text('Forecast unavailable. Retry'),
                ),
              ),
        const StyleSettings(),
      ],
    );
  }
}
