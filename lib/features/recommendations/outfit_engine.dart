import 'dart:convert';
import 'dart:math' as math;

import 'package:uuid/uuid.dart';

import '../outfits/domain/outfit.dart';
import '../wardrobe/domain/wardrobe.dart';
import '../weather/style_preferences_model.dart';

enum OutfitReason {
  weatherWarm,
  weatherLight,
  colorHarmony,
  sharedStyle,
  preferredStyle,
  preferredColor,
  preferredPresentation,
  coverage,
  rotation,
  complete,
}

typedef OutfitSuggestion = ({
  Outfit outfit,
  List<String> reasons,
  double score,
  int recency,
  List<OutfitReason> reasonCodes,
});
typedef OutfitChoices = ({List<OutfitSuggestion> options, String message});

Set<String> _tags(ClothingItem item) => item.tags
    .map((tag) => tag.trim().toLowerCase().replaceAll('_', ' '))
    .toSet();

// Preferences are displayed as named swatches. Assign each custom garment
// shade to its closest swatch, while also supporting an exact custom hex.
String paletteColor(String hex) {
  final rgb = int.tryParse(hex.replaceFirst('#', ''), radix: 16);
  if (rgb == null) return hex.toUpperCase();
  var nearest = hex;
  var shortest = double.infinity;
  for (final entry in wardrobePalette.values) {
    final other = int.parse(entry.substring(1), radix: 16);
    final red = (rgb >> 16) - (other >> 16);
    final green = ((rgb >> 8) & 255) - ((other >> 8) & 255);
    final blue = (rgb & 255) - (other & 255);
    final distance = 2 * red * red + 4 * green * green + 3 * blue * blue;
    if (distance < shortest) {
      shortest = distance.toDouble();
      nearest = entry;
    }
  }
  return nearest;
}

double? _hue(String color) {
  final rgb = int.tryParse(color.replaceFirst('#', ''), radix: 16);
  if (rgb == null) return null;
  final r = rgb >> 16, g = (rgb >> 8) & 255, b = rgb & 255;
  final high = math.max(r, math.max(g, b));
  final delta = high - math.min(r, math.min(g, b));
  if (high < 35 || delta < 28) return null;
  if (high == r) return (60 * (g - b) / delta) % 360;
  return high == g ? 120 + 60 * (b - r) / delta : 240 + 60 * (r - g) / delta;
}

double colorHarmony(String first, String second) {
  final a = _hue(first), b = _hue(second);
  if (a == null || b == null) return 1;
  final diff = (a - b).abs();
  final distance = math.min(diff, 360 - diff);
  return distance <= 40 || distance >= 150 ? 1 : 0.35;
}

String compositionKey(Iterable<String> ids) => jsonEncode(ids.toList()..sort());

OutfitChoices recommendOutfits(
  List<ClothingItem> wardrobe, {
  StylePreferences preferences = const StylePreferences(),
  OutfitWeather? weather,
  Set<String> pinned = const {},
  Set<String> excluded = const {},
  Map<String, int> recentItems = const {},
  Map<String, int> recentCombinations = const {},
}) {
  OutfitChoices empty(String message) => (options: const [], message: message);
  final eligible = <String, List<ClothingItem>>{};
  final modest = preferences.coverage != 'Standard';
  final wantsHeadwear = preferences.coverage == 'Hijab-friendly';
  final tags = {for (final item in wardrobe) item.id: _tags(item)};
  final palette = {
    for (final i in wardrobe) i.id: paletteColor(i.primaryColorHex),
  };
  bool matchesColor(ClothingItem item, Set<String> colors) =>
      colors.contains(item.primaryColorHex.toUpperCase()) ||
      colors.contains(palette[item.id]);
  for (final item in wardrobe) {
    if (excluded.contains(item.id) ||
        matchesColor(item, preferences.avoidedColors)) {
      continue;
    }
    final attributes = tags[item.id]!;
    if (modest &&
        {'Tops', 'Bottoms', 'Dresses'}.contains(item.category) &&
        !attributes.contains('modest')) {
      continue;
    }
    (eligible[item.category] ??= []).add(item);
  }
  final retained = eligible.values
      .expand((items) => items)
      .where((item) => pinned.contains(item.id))
      .toList();
  if (retained.length != pinned.length ||
      retained.map((i) => i.category).toSet().length != pinned.length) {
    return empty('Choose compatible pinned pieces or change your filters.');
  }
  final perceivedHigh = weather == null
      ? null
      : weather.high + 3 * preferences.comfortBias;
  bool warm(ClothingItem item) =>
      item.category == 'Outerwear' || tags[item.id]!.contains('winter');
  int priority(ClothingItem item) {
    final attrs = tags[item.id]!;
    return (matchesColor(item, preferences.preferredColors) ? 10 : 0) +
        (attrs.intersection(preferences.styles).isNotEmpty ? 8 : 0) +
        (perceivedHigh != null &&
                ((perceivedHigh <= 18 && warm(item)) ||
                    (perceivedHigh >= 27 && !warm(item)))
            ? 8
            : 0) -
        (recentItems[item.id] ?? 0);
  }

  List<ClothingItem> slot(String category) {
    final choices = eligible[category] ?? [];
    final fixed = choices.where((item) => pinned.contains(item.id)).toList();
    if (fixed.isNotEmpty) return fixed;
    choices.sort((a, b) {
      final order = priority(b).compareTo(priority(a));
      return order == 0 ? a.id.compareTo(b.id) : order;
    });
    return choices.take(6).toList();
  }

  final shoes = slot('Footwear'),
      tops = slot('Tops'),
      bottoms = slot('Bottoms'),
      dresses = slot('Dresses');
  final headwear = slot('Headwear'),
      outerwear = slot('Outerwear'),
      accessories = slot('Accessories');
  final missing = [
    if (shoes.isEmpty) 'footwear',
    if (dresses.isEmpty && (tops.isEmpty || bottoms.isEmpty))
      '${[if (tops.isEmpty) 'a top', if (bottoms.isEmpty) 'a bottom'].join(' and ')} (or a dress)',
    if (wantsHeadwear && headwear.isEmpty) 'headwear',
  ];
  if (missing.isNotEmpty) {
    return empty(
      'Add ${missing.join(', ')} or adjust your filters.${modest ? ' Tag covered tops, bottoms and dresses “modest”.' : ''}',
    );
  }
  final looks = <OutfitSuggestion>[];
  for (final base in [
    for (final dress in dresses) [dress],
    for (final top in tops)
      for (final bottom in bottoms) [top, bottom],
  ]) {
    for (final shoe in shoes) {
      final garments = [
        ...base,
        shoe,
        if (outerwear.isNotEmpty &&
            ((perceivedHigh ?? 25) <= 18 ||
                pinned.contains(outerwear.first.id)))
          outerwear.first,
        if (headwear.isNotEmpty &&
            (wantsHeadwear || pinned.contains(headwear.first.id)))
          headwear.first,
        if (accessories.isNotEmpty && pinned.contains(accessories.first.id))
          accessories.first,
      ];
      final ids = garments.map((item) => item.id).toSet();
      if (ids.length != garments.length || !ids.containsAll(pinned)) continue;
      final key = compositionKey(ids);
      final explanations = <OutfitReason, String>{};
      final isWarm = garments.any(warm);
      var thermal = 0.5;
      if (perceivedHigh != null) {
        thermal = perceivedHigh >= 27
            ? (isWarm ? 0 : 1)
            : perceivedHigh <= 18
            ? (isWarm ? 1 : 0)
            : 0.5;
        if (thermal == 1) {
          explanations[isWarm
                  ? OutfitReason.weatherWarm
                  : OutfitReason.weatherLight] =
              '${isWarm ? 'Warm layers' : 'Light pieces'} suit the ${weather!.high.round()}°C forecast high.';
        }
      }
      var pairs = 0, harmony = 0.0;
      for (var i = 0; i < garments.length; i++) {
        for (var j = i + 1; j < garments.length; j++) {
          pairs++;
          harmony += colorHarmony(
            garments[i].primaryColorHex,
            garments[j].primaryColorHex,
          );
        }
      }
      harmony /= pairs;
      if (harmony >= 0.9) {
        explanations[OutfitReason.colorHarmony] =
            'The colors form neutral, related or complementary pairs.';
      }
      const styles = {
        'casual',
        'smart casual',
        'formal',
        'sporty',
        'streetwear',
      };
      final styleCounts = <String, int>{};
      for (final item in garments) {
        for (final style in tags[item.id]!.intersection(styles)) {
          styleCounts[style] = (styleCounts[style] ?? 0) + 1;
        }
      }
      final coherent =
          styleCounts.values.fold<int>(0, math.max) / garments.length;
      if (coherent > 0.5) {
        final shared = styleCounts.entries
            .firstWhere((entry) => entry.value / garments.length == coherent)
            .key;
        explanations[OutfitReason.sharedStyle] =
            'The pieces share a $shared style.';
      }
      final favoriteStyle = styleCounts.keys
          .where(preferences.styles.contains)
          .firstOrNull;
      final favoriteColor = garments.any(
        (i) => matchesColor(i, preferences.preferredColors),
      );
      final presentation = preferences.presentation.toLowerCase();
      final matchesPresentation =
          presentation != 'flexible' &&
          garments.any((i) => tags[i.id]!.contains(presentation));
      final requests = [
        if (preferences.styles.isNotEmpty) favoriteStyle != null,
        if (preferences.preferredColors.isNotEmpty) favoriteColor,
        if (presentation != 'flexible') matchesPresentation,
      ];
      final personal = requests.isEmpty
          ? 0.5
          : requests.where((x) => x).length / requests.length;
      if (favoriteStyle != null) {
        explanations[OutfitReason.preferredStyle] =
            'Includes your preferred $favoriteStyle style.';
      }
      if (favoriteColor) {
        explanations[OutfitReason.preferredColor] =
            'Includes a preferred color.';
      }
      if (matchesPresentation) {
        explanations[OutfitReason.preferredPresentation] =
            'Includes a garment tagged $presentation.';
      }
      if (modest) {
        explanations[OutfitReason.coverage] =
            'Uses your reviewed modest coverage tags${wantsHeadwear ? ' and headwear' : ''}.';
      }
      final recency = recentCombinations[key] ?? 0;
      final rotation = recency > 0
          ? 0.0
          : 1 -
                garments
                        .map(
                          (i) => (recentItems[i.id] ?? 0).clamp(
                            0,
                            preferences.restDays,
                          ),
                        )
                        .reduce((a, b) => a + b) /
                    (preferences.restDays * garments.length);
      if (rotation == 1) {
        explanations[OutfitReason.rotation] =
            'These pieces have no recent wear or plans in the past ${preferences.restDays} days.';
      }
      final score =
          30 * thermal +
          25 * harmony +
          20 * coherent +
          15 * personal +
          10 * rotation;
      if (explanations.isEmpty) {
        explanations[OutfitReason.complete] =
            'Completes an outfit from the pieces available in your wardrobe.';
      }
      final outfit = Outfit(
        const Uuid().v5(Namespace.url.value, 'ai-wardrobe/combination/$key'),
        '${base.first.name} look',
        [
          for (final item in garments)
            OutfitPiece(
              categoryBySlot.entries
                  .firstWhere((slot) => slot.value == item.category)
                  .key,
              item.id,
            ),
        ],
        source: 'ai',
      );
      looks.add((
        outfit: outfit,
        reasons: List.unmodifiable(explanations.values),
        reasonCodes: List.unmodifiable(explanations.keys),
        score: score,
        recency: recency,
      ));
    }
  }
  looks.sort((a, b) {
    if (a.recency != b.recency) return a.recency.compareTo(b.recency);
    final rank = b.score.compareTo(a.score);
    return rank == 0 ? a.outfit.id.compareTo(b.outfit.id) : rank;
  });
  return (
    options: looks.take(30).toList(growable: false),
    message: looks.isEmpty
        ? 'Change your pins to allow a complete outfit.'
        : '',
  );
}
