import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'preference_store.dart';

typedef WeatherCity = ({
  String label,
  double latitude,
  double longitude,
  String timezone,
});

final weatherCityProvider = StreamProvider<WeatherCity?>((ref) async* {
  final store = await ref.watch(preferenceStoreProvider.future);
  yield* store.watch('city').map((value) {
    if (value == null) return null;
    return (
      label: value['label'] as String,
      latitude: (value['latitude'] as num).toDouble(),
      longitude: (value['longitude'] as num).toDouble(),
      timezone: value['timezone'] as String? ?? 'auto',
    );
  });
});

Future<void> saveWeatherCity(WidgetRef ref, WeatherCity? city) async {
  final store = await ref.read(preferenceStoreProvider.future);
  await store.write(
    'city',
    city == null
        ? null
        : {
            'label': city.label,
            'latitude': city.latitude,
            'longitude': city.longitude,
            'timezone': city.timezone,
          },
  );
}
