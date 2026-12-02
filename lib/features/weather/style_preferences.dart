import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:timezone/data/latest.dart' as zones;
import 'package:timezone/timezone.dart' as tz;

import '../../data/wardrobe_providers.dart';
import 'preference_store.dart';
import 'style_preferences_model.dart';
import 'weather_location.dart';

export 'style_preferences_model.dart';

final stylePreferencesProvider = StreamProvider<StylePreferences>((ref) async* {
  final store = await ref.watch(preferenceStoreProvider.future);
  yield* store.watch('style').map(StylePreferences.fromJson);
});

final _locations = (() {
  zones.initializeTimeZones();
  return tz.timeZoneDatabase.locations;
})();

bool supportsZone(String zone) =>
    zone == 'auto' || _locations.containsKey(zone);

DateTime calendarDateInZone(DateTime instant, String zone) {
  final location = _locations[zone];
  final local = location == null
      ? instant.toLocal()
      : tz.TZDateTime.from(instant, location);
  return DateTime(local.year, local.month, local.day);
}

final effectiveTimezoneProvider = Provider<String>((ref) {
  final explicit =
      ref.watch(stylePreferencesProvider).value?.timezone ?? 'auto';
  if (explicit != 'auto' && supportsZone(explicit)) return explicit;
  return ref.watch(weatherCityProvider).value?.timezone ?? 'auto';
});

final wardrobeTodayProvider = Provider<DateTime>(
  (ref) => calendarDateInZone(
    ref.watch(clockProvider)(),
    ref.watch(effectiveTimezoneProvider),
  ),
);
