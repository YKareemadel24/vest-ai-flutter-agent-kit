import 'package:ai_wardrobe_app/features/weather/preference_store.dart';
import 'package:ai_wardrobe_app/features/weather/style_preferences.dart';
import 'package:ai_wardrobe_app/features/weather/wardrobe_weather.dart';
import 'package:ai_wardrobe_app/features/weather/style_settings.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sembast/sembast_memory.dart';

void main() {
  testWidgets('settings save selected coverage and reject unknown time zones', (
    tester,
  ) async {
    final db = await newDatabaseFactoryMemory().openDatabase('editor');
    addTearDown(db.close);
    final store = LocalPreferenceStore(db);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [preferenceStoreProvider.overrideWith((ref) async => store)],
        child: const MaterialApp(home: Scaffold(body: StyleSettings())),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Styling preferences'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Modest'));
    await tester.dragUntilVisible(
      find.byType(TextFormField),
      find.byType(ListView),
      const Offset(0, -300),
    );
    await tester.enterText(find.byType(TextFormField), 'Missing/Zone');
    await tester.ensureVisible(find.text('Save preferences'));
    await tester.tap(find.text('Save preferences'));
    await tester.pump();
    expect(find.textContaining('Enter an IANA'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField), 'Asia/Tokyo');
    await tester.ensureVisible(find.text('Save preferences'));
    await tester.tap(find.text('Save preferences'));
    await tester.pumpAndSettle();
    expect(find.text('Modest coverage · Asia/Tokyo'), findsOneWidget);
  });

  test('explicit local date follows DST rather than device midnight', () {
    expect(
      calendarDateInZone(DateTime.utc(2026, 7, 1, 4, 30), 'America/New_York'),
      DateTime(2026, 7, 1),
    );
    expect(
      calendarDateInZone(DateTime.utc(2026, 1, 1, 4, 30), 'America/New_York'),
      DateTime(2025, 12, 31),
    );
  });

  test('old preferences default safely and explicit choices persist', () async {
    final db = await newDatabaseFactoryMemory().openDatabase('style');
    addTearDown(db.close);
    final store = LocalPreferenceStore(db);
    expect(
      StylePreferences.fromJson(await store.watch('style').first).coverage,
      'Standard',
    );
    const prefs = StylePreferences(
      coverage: 'Hijab-friendly',
      styles: {'casual'},
      preferredColors: {'#FFFFFF'},
      avoidedColors: {'#000000'},
      comfortBias: 1,
      presentation: 'Flexible',
      timezone: 'Africa/Cairo',
    );
    await store.write('style', prefs.toJson());
    final recovered = StylePreferences.fromJson(
      await LocalPreferenceStore(db).watch('style').first,
    );
    expect(recovered.toJson(), prefs.toJson());
    await store.write('style', null);
    expect(await store.watch('style').first, isNull);
  });

  test(
    'forecast cache expires, isolates queries and marks stale offline data',
    () async {
      final db = await newDatabaseFactoryMemory().openDatabase('weather');
      addTearDown(db.close);
      var now = DateTime.utc(2026, 11, 27);
      final cache = ForecastCache(db, () => now);
      const city = (
        latitude: 30.0,
        longitude: 31.0,
        label: 'Cairo',
        timezone: 'Africa/Cairo',
      );
      var calls = 0;
      Future<Map<String, ({double low, double high, int? rain})>>
      fetch() async {
        if (++calls > 1) throw StateError('offline');
        return {'2026-11-27': (low: 11.0, high: 19.0, rain: null)};
      }

      final first = await cache.load(city, 'Africa/Cairo', fetch);
      expect(first.stale, isFalse);
      expect(first.days['2026-12-30'], isNull);
      now = now.add(const Duration(minutes: 10));
      expect((await cache.load(city, 'Africa/Cairo', fetch)).days, first.days);
      expect(calls, 1);
      await expectLater(cache.load(city, 'UTC', fetch), throwsStateError);
      now = now.add(const Duration(hours: 1));
      final fallback = await cache.load(city, 'Africa/Cairo', fetch);
      expect(fallback.stale, isTrue);
      expect(fallback.days, first.days);
      now = now.add(const Duration(days: 2));
      await expectLater(
        cache.load(city, 'Africa/Cairo', fetch),
        throwsStateError,
      );
    },
  );
}
