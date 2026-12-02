import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:sembast/sembast.dart';

import '../../data/wardrobe_providers.dart';
import '../outfits/domain/outfit.dart';

import 'style_preferences.dart';
import 'weather_location.dart';

export 'weather_location.dart';

abstract interface class WeatherRepository {
  Future<List<WeatherCity>> search(String city);
  Future<Map<String, OutfitWeather>> forecast(
    WeatherCity city, {
    String timezone = 'auto',
  });
}

final weatherRepositoryProvider = Provider<WeatherRepository>((ref) {
  final client = http.Client();
  ref.onDispose(client.close);
  return OpenMeteoWeather(client);
});

typedef ForecastReport = ({
  Map<String, OutfitWeather> days,
  DateTime fetchedAt,
  bool stale,
});

class ForecastCache {
  ForecastCache(this.database, this.clock);
  final Database database;
  final DateTime Function() clock;
  final _last = stringMapStoreFactory.store('forecast_cache').record('last');

  Future<ForecastReport> load(
    WeatherCity city,
    String timezone,
    Future<Map<String, OutfitWeather>> Function() fetch,
  ) async {
    final key = '${city.latitude},${city.longitude},$timezone';
    final now = clock().toUtc();
    final saved = await _last.get(database);
    ForecastReport? cached;
    if (saved != null && saved['key'] == key) {
      final fetched = DateTime.tryParse(saved['fetchedAt'] as String? ?? '');
      final age = fetched == null ? null : now.difference(fetched);
      if (fetched != null &&
          age != null &&
          !age.isNegative &&
          age < const Duration(hours: 24)) {
        final raw = saved['days'] as Map;
        cached = (
          days: {
            for (final entry in raw.entries)
              entry.key as String: (
                low: (entry.value['low'] as num).toDouble(),
                high: (entry.value['high'] as num).toDouble(),
                rain: entry.value['rain'] as int?,
              ),
          },
          fetchedAt: fetched,
          stale: age >= const Duration(minutes: 30),
        );
        if (!cached.stale) return cached;
      }
    }

    final Map<String, OutfitWeather> days;
    try {
      days = await fetch();
    } catch (_) {
      if (cached != null) return cached;
      rethrow;
    }
    await _last.put(database, {
      'key': key,
      'fetchedAt': now.toIso8601String(),
      'days': {
        for (final e in days.entries)
          e.key: {
            'low': e.value.low,
            'high': e.value.high,
            'rain': e.value.rain,
          },
      },
    });
    return (days: days, fetchedAt: now, stale: false);
  }
}

final forecastReportProvider = FutureProvider.autoDispose
    .family<ForecastReport, WeatherCity>((ref, city) async {
      final timezone = ref.watch(effectiveTimezoneProvider);
      final weather = ref.watch(weatherRepositoryProvider);
      final clock = ref.watch(clockProvider);
      final databaseFuture = ref.watch(databaseProvider.future);
      final timer = Timer(const Duration(minutes: 30), ref.invalidateSelf);
      ref.onDispose(timer.cancel);
      return ForecastCache(
        await databaseFuture,
        clock,
      ).load(city, timezone, () => weather.forecast(city, timezone: timezone));
    }, retry: (_, _) => null);

final forecastProvider = FutureProvider.autoDispose
    .family<Map<String, OutfitWeather>, WeatherCity>((ref, city) async {
      final report = await ref.watch(forecastReportProvider(city).future);
      return report.stale ? {} : report.days;
    }, retry: (_, _) => null);

final staleForecastProvider = Provider.autoDispose
    .family<AsyncValue<bool>, WeatherCity>(
      (ref, city) =>
          ref.watch(forecastReportProvider(city)).whenData((r) => r.stale),
    );

class OpenMeteoWeather implements WeatherRepository {
  OpenMeteoWeather(this._client);

  final http.Client _client;

  Future<Map<String, dynamic>> _get(
    String host,
    String path,
    Map<String, String> parameters,
  ) async {
    final response = await _client
        .get(Uri.https(host, path, parameters))
        .timeout(const Duration(seconds: 12));
    if (response.statusCode != 200) {
      throw const FormatException('Weather provider unavailable.');
    }
    return jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
  }

  @override
  Future<List<WeatherCity>> search(String city) async {
    final data = await _get('geocoding-api.open-meteo.com', '/v1/search', {
      'name': city,
      'count': '8',
      'language': 'en',
    });
    return [
      for (final result in (data['results'] as List? ?? const []))
        (
          label: <String>{
            result['name'] as String,
            if (result['admin1'] case final String region) region,
            if (result['country'] case final String country) country,
          }.join(', '),
          latitude: (result['latitude'] as num).toDouble(),
          longitude: (result['longitude'] as num).toDouble(),
          timezone: result['timezone'] as String? ?? 'auto',
        ),
    ];
  }

  @override
  Future<Map<String, OutfitWeather>> forecast(
    WeatherCity city, {
    String timezone = 'auto',
  }) async {
    final data = await _get('api.open-meteo.com', '/v1/forecast', {
      'latitude': city.latitude.toString(),
      'longitude': city.longitude.toString(),
      'timezone': timezone,
      'forecast_days': '10',
      'daily':
          'temperature_2m_min,temperature_2m_max,precipitation_probability_max',
    });
    final daily = data['daily'] as Map<String, dynamic>;
    final days = daily['time'] as List;
    final lows = daily['temperature_2m_min'] as List;
    final highs = daily['temperature_2m_max'] as List;
    final rain = daily['precipitation_probability_max'] as List;
    if ([lows.length, highs.length, rain.length].any((n) => n != days.length)) {
      throw const FormatException('Incomplete weather forecast.');
    }
    return {
      for (var i = 0; i < days.length; i++)
        if (days[i] case final String day)
          if (lows[i] case final num low)
            if (highs[i] case final num high)
              day: (
                low: low.toDouble(),
                high: high.toDouble(),
                rain: rain[i] as int?,
              ),
    };
  }
}
