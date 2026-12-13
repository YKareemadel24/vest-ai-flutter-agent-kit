import 'package:ai_wardrobe_app/data/demo.dart';
import 'package:ai_wardrobe_app/data/local_wardrobe.dart';
import 'package:ai_wardrobe_app/features/recommendations/outfit_engine.dart';
import 'package:ai_wardrobe_app/features/weather/style_preferences.dart';
import 'package:ai_wardrobe_app/features/weather/wardrobe_weather.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'test_app.dart';

// One neutral colour and no style tags, so only the weather separates looks.
ClothingItem piece(
  String id,
  String category,
  String type,
  List<String> seasons,
  int warmth,
) => ClothingItem(
  id,
  id,
  '',
  category,
  '#565656',
  const [],
  0,
  garmentType: type,
  seasons: seasons,
  warmthLevel: warmth,
);

const cold = (low: 5.0, high: 12.0, rain: null as int?);
const hot = (low: 24.0, high: 34.0, rain: null as int?);
const mild = (low: 16.0, high: 24.0, rain: null as int?);

final closet = [
  piece('linen-shirt', 'Tops', 'Shirt', ['Summer', 'Spring'], 1),
  piece('tee', 'Tops', 'T-Shirt', ['Summer'], 1),
  piece('winter-shirt', 'Tops', 'Shirt', ['Autumn', 'Winter', 'Spring'], 3),
  piece('sweater', 'Tops', 'Sweater', ['Autumn', 'Winter'], 4),
  piece('jeans', 'Bottoms', 'Jeans', ['Spring', 'Autumn', 'Winter'], 3),
  piece('shorts', 'Bottoms', 'Trousers', ['Summer'], 1),
  piece('sneakers', 'Footwear', 'Shoes', ['Spring', 'Summer', 'Autumn'], 2),
  piece('boots', 'Footwear', 'Shoes', ['Autumn', 'Winter'], 3),
  piece('blazer', 'Outerwear', 'Blazer', ['Autumn', 'Spring'], 3),
  piece('coat', 'Outerwear', 'Jacket', ['Winter'], 5),
];

Set<String> tops(OutfitChoices result) =>
    result.options.map((look) => look.outfit.pieces.first.itemId).toSet();
Set<String> layers(OutfitChoices result) => result.options
    .map(
      (look) =>
          look.outfit.pieces.firstWhere((p) => p.slot == 'Outerwear').itemId,
    )
    .toSet();
const weatherCodes = {OutfitReason.weatherWarm, OutfitReason.weatherLight};
const seasonGapCode = {OutfitReason.seasonGap};
bool claimsWeather(OutfitSuggestion look) =>
    look.reasonCodes.any(const {...weatherCodes, ...seasonGapCode}.contains);

class FakeWeather implements WeatherRepository {
  FakeWeather(this.days);
  final Map<String, OutfitWeather> days;

  @override
  Future<List<WeatherCity>> search(String city) async => const [];

  @override
  Future<Map<String, OutfitWeather>> forecast(
    WeatherCity city, {
    String timezone = 'auto',
  }) async => days;
}

const cairo = (
  label: 'Cairo',
  latitude: 30.04,
  longitude: 31.24,
  timezone: 'Africa/Cairo',
);

Future<void> launch(WidgetTester tester, OutfitWeather forecast) async {
  await tester.binding.setSurfaceSize(const Size(394, 820));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    testApp(city: cairo, weather: FakeWeather({localDay(demoToday): forecast})),
  );
  await tester.pumpAndSettle();
}

void main() {
  test('a cold day never pairs a summer top when an in-season top exists', () {
    final result = recommendOutfits(closet, weather: cold);
    expect(tops(result), {'winter-shirt', 'sweater'});
    expect(
      result.options.every(
        (look) => look.reasonCodes.contains(OutfitReason.weatherWarm),
      ),
      isTrue,
    );
    expect(
      result.options.any(
        (look) => look.reasonCodes.any(seasonGapCode.contains),
      ),
      isFalse,
    );
    expect(result.options.first.reasons.first, contains('5–12°C'));
  });

  test('a hot day drops winter pieces and adds no layer', () {
    final result = recommendOutfits(closet, weather: hot);
    expect(tops(result), {'linen-shirt', 'tee'});
    final used = result.options
        .expand((look) => look.outfit.pieces.map((p) => p.itemId))
        .toSet();
    expect(used, {'linen-shirt', 'tee', 'shorts', 'sneakers'});
    expect(
      result.options.every(
        (look) => look.reasonCodes.contains(OutfitReason.weatherLight),
      ),
      isTrue,
    );
    expect(result.options.first.reasons.first, contains('24–34°C'));
  });

  test('the layer is the one that fits the forecast', () {
    final lightLayers = [
      ...closet.where(
        (item) => !{'sweater', 'shorts', 'boots'}.contains(item.id),
      ),
    ];
    // A cold morning with a mild afternoon only needs a light layer.
    expect(
      layers(
        recommendOutfits(lightLayers, weather: (low: 9, high: 21, rain: null)),
      ),
      {'blazer'},
    );
    expect(
      layers(
        recommendOutfits(lightLayers, weather: (low: 0, high: 6, rain: null)),
      ),
      {'coat'},
    );
  });

  test('a mild day keeps every season and claims no weather fit', () {
    final result = recommendOutfits(closet, weather: mild);
    expect(tops(result), {'linen-shirt', 'tee', 'winter-shirt', 'sweater'});
    expect(result.options.any(claimsWeather), isFalse);
  });

  test(
    'summer tops return with an honest notice when nothing suits the cold',
    () {
      final result = recommendOutfits([
        ...closet.take(2),
        closet[4],
        closet[6],
      ], weather: cold);
      expect(result.options, isNotEmpty);
      expect(result.options.first.reasonCodes.first, OutfitReason.seasonGap);
      expect(
        result.options.first.reasons.first,
        'Your wardrobe has no cold-weather tops, so this look uses pieces from other seasons.',
      );
      expect(
        result.options.any(
          (look) => weatherCodes.any(look.reasonCodes.contains),
        ),
        isFalse,
      );
    },
  );

  test('a missing slot is still reported on a cold day', () {
    final incomplete = [closet[0], closet[3], closet[4]];
    expect(
      recommendOutfits(incomplete, weather: cold).message,
      recommendOutfits(incomplete).message,
    );
    expect(
      recommendOutfits(incomplete, weather: cold).message,
      contains('footwear'),
    );
    expect(
      recommendOutfits(incomplete, weather: cold).message,
      isNot(contains('top')),
    );
  });

  test('a pinned summer shirt stays without a warmth claim', () {
    final result = recommendOutfits(
      closet,
      weather: cold,
      pinned: {'linen-shirt'},
    );
    expect(tops(result), {'linen-shirt'});
    expect(result.options.any(claimsWeather), isFalse);
  });

  test('comfort bias moves a cool morning into the cold season', () {
    const coolMorning = (low: 14.0, high: 22.0, rain: null as int?);
    expect(tops(recommendOutfits(closet, weather: coolMorning)), {
      'linen-shirt',
      'tee',
      'winter-shirt',
      'sweater',
    });
    expect(
      tops(
        recommendOutfits(
          closet,
          weather: coolMorning,
          preferences: const StylePreferences(comfortBias: -1),
        ),
      ),
      {'winter-shirt', 'sweater'},
    );
  });

  test('season tags stand in when seasons were never reviewed', () {
    final tagged = [
      ClothingItem('tee', 'tee', '', 'Tops', '#565656', ['summer'], 0),
      ClothingItem('knit', 'knit', '', 'Tops', '#565656', ['winter'], 0),
      ClothingItem('plain', 'plain', '', 'Tops', '#565656', [], 0),
      closet[4],
      closet[5],
      closet[6],
    ];
    expect(tops(recommendOutfits(tagged, weather: cold)), {'knit', 'plain'});
    expect(tops(recommendOutfits(tagged, weather: hot)), {'tee', 'plain'});
  });

  test(
    'without a forecast every piece stays and no weather reason appears',
    () {
      final result = recommendOutfits(closet);
      expect(tops(result), {'linen-shirt', 'tee', 'winter-shirt', 'sweater'});
      expect(
        result.options.any(
          (look) => look.outfit.pieces.any((p) => p.slot == 'Outerwear'),
        ),
        isFalse,
      );
      expect(result.options.any(claimsWeather), isFalse);
      expect(result.options.first.reasons.join(' '), isNot(contains('°C')));
    },
  );

  test('saved looks rank by the same garment warmth', () {
    final saved = [
      const Outfit('linen', 'Linen', [
        OutfitPiece('Top', 'linen-shirt'),
        OutfitPiece('Bottom', 'shorts'),
        OutfitPiece('Footwear', 'sneakers'),
      ]),
      const Outfit('knit', 'Knit', [
        OutfitPiece('Top', 'sweater'),
        OutfitPiece('Bottom', 'jeans'),
        OutfitPiece('Footwear', 'boots'),
        OutfitPiece('Outerwear', 'coat'),
      ]),
    ];
    final snapshot = WardrobeSnapshot(closet, saved, {}, {});
    final day = DateTime(2026, 12, 13);
    expect(snapshot.rankedOutfits(day, weather: cold).first.id, 'knit');
    expect(snapshot.rankedOutfits(day, weather: hot).first.id, 'linen');
  });

  testWidgets('Home explains why a suggestion suits a cold forecast', (
    tester,
  ) async {
    await launch(tester, cold);
    await tester.tap(find.byTooltip('Suggest an outfit'));
    await tester.pumpAndSettle();
    expect(find.text('Suggested outfit'), findsOneWidget);
    expect(find.textContaining('Warm layers'), findsOneWidget);
    expect(find.textContaining('5–12°C forecast'), findsOneWidget);
    await tester.tap(find.text('View Outfit Details'));
    await tester.pumpAndSettle();
    expect(find.text('Why it matches'), findsOneWidget);
    for (final summer in ['Linen shirt', 'Rose T-shirt', 'Sage T-shirt']) {
      expect(find.text(summer), findsNothing);
    }
  });

  testWidgets('Home explains why a suggestion suits a hot forecast', (
    tester,
  ) async {
    await launch(tester, hot);
    await tester.tap(find.byTooltip('Suggest an outfit'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Light pieces'), findsOneWidget);
    expect(find.textContaining('24–34°C forecast'), findsOneWidget);
    await tester.tap(find.text('View Outfit Details'));
    await tester.pumpAndSettle();
    for (final winter in [
      'Charcoal hoodie',
      'Ribbed sweater',
      'Camel blazer',
    ]) {
      expect(find.text(winter), findsNothing);
    }
  });
}
