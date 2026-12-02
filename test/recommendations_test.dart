import 'package:ai_wardrobe_app/features/recommendations/outfit_engine.dart';
import 'package:ai_wardrobe_app/features/weather/style_preferences_model.dart';
import 'package:ai_wardrobe_app/data/demo.dart';
import 'package:ai_wardrobe_app/data/local_wardrobe.dart';
import 'package:flutter_test/flutter_test.dart';

ClothingItem item(String id, String category, List<String> tags) =>
    ClothingItem(id, id, '', category, '#565656', tags, 0);
void main() {
  final clothes = [
    item('tee', 'Tops', ['summer', 'casual']),
    item('pullover', 'Tops', ['winter', 'modest']),
    item('jeans', 'Bottoms', ['modest', 'casual']),
    item('shoes', 'Footwear', ['casual']),
    item('scarf', 'Headwear', []),
    item('dress', 'Dresses', ['modest']),
  ];
  test('owned combinations, stable order, coverage, pins and exclusions', () {
    final prefs = StylePreferences(coverage: 'Hijab-friendly');
    final result = recommendOutfits(
      clothes,
      preferences: prefs,
      pinned: {'pullover'},
      excluded: {'dress'},
    );
    expect(result.options, hasLength(1));
    expect(
      result.options.single.outfit.pieces.map((p) => p.itemId),
      unorderedEquals(['pullover', 'jeans', 'shoes', 'scarf']),
    );
    expect(
      recommendOutfits(
        clothes.reversed.toList(),
        preferences: prefs,
        pinned: {'pullover'},
        excluded: {'dress'},
      ).options.first.outfit.id,
      result.options.first.outfit.id,
    );
    expect(
      result.options.single.reasons.join(' '),
      isNot(contains('forecast')),
    );
    expect(recommendOutfits(clothes, pinned: {'absent'}).options, isEmpty);
  });
  test(
    'heat favors lightweight pieces, missing wardrobe has actionable reason',
    () {
      final result = recommendOutfits(
        clothes.where((i) => i.id != 'dress').toList(),
        weather: (low: 24, high: 32, rain: null),
      );
      expect(
        result.options.first.outfit.pieces.map((p) => p.itemId),
        contains('tee'),
      );
      expect(result.options.first.reasons.join(' '), contains('32°C'));
      expect(
        recommendOutfits(
          clothes.where((i) => i.category != 'Footwear').toList(),
        ).message,
        contains('footwear'),
      );
      expect(
        recommendOutfits([clothes.last, clothes[3]])
            .options
            .single
            .outfit
            .pieces
            .length,
        2,
      );
    },
  );
  test(
    'color preferences accept custom shades and report the scored preference',
    () {
      final navy = ClothingItem(
        'navy',
        'Navy top',
        '',
        'Tops',
        '#12121A',
        [],
        0,
      );
      final rose = ClothingItem(
        'rose',
        'Rose top',
        '',
        'Tops',
        '#DF2467',
        [],
        0,
      );
      final options = recommendOutfits(
        [navy, rose, clothes[2], clothes[3]],
        preferences: const StylePreferences(
          avoidedColors: {'#000000'},
          preferredColors: {'#E91E63'},
        ),
      ).options;
      final many = recommendOutfits([
        for (var i = 0; i < 8; i++) item('a$i', 'Tops', []),
        rose,
        clothes[2],
        clothes[3],
      ], preferences: const StylePreferences(preferredColors: {'#E91E63'}));
      expect(
        many.options.first.outfit.pieces.map((p) => p.itemId),
        contains('rose'),
      );
      expect(options, hasLength(1));
      expect(
        options.first.outfit.pieces.map((p) => p.itemId),
        contains('rose'),
      );
      expect(options.first.reasons, contains('Includes a preferred color.'));
      expect(options.first.reasonCodes, contains(OutfitReason.preferredColor));
      expect(options.first.reasons.join(' '), isNot(contains('forecast')));
    },
  );
  test('two eligible looks alternate throughout ten dates', () {
    final snapshot = WardrobeSnapshot(clothes.take(4).toList(), [], {}, {});
    final plans = snapshot.planGeneratedDays(
      DateTime(2027, 1, 29),
      {},
      const StylePreferences(),
    );
    expect(plans.filled, 10);
    String? previous;
    for (var index = 0; index < 10; index++) {
      final outfit = plans.snapshot.forDate(DateTime(2027, 1, 29 + index))!;
      expect(outfit.id, isNot(previous));
      previous = outfit.id;
    }
  });
  test('color harmony is symmetric', () {
    expect(
      colorHarmony('#DF2540', '#22AC88'),
      colorHarmony('#22AC88', '#DF2540'),
    );
  });
}
