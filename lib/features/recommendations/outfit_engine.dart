import 'dart:convert';
import 'dart:math' as math;

import 'package:uuid/uuid.dart';

import '../outfits/domain/outfit.dart';
import '../wardrobe/domain/wardrobe.dart';
import '../weather/style_preferences_model.dart';

enum OutfitReason {
  weatherWarm,
  weatherLight,
  seasonGap,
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

const _coldSeasons = {'autumn', 'winter'};
const _warmSeasons = {'spring', 'summer'};
const _heavyTypes = {'Sweater', 'Hoodie', 'Cardigan'};

/// Seasons a garment suits: its reviewed seasons, or its season tags when none
/// were reviewed. Empty means every season.
Set<String> garmentSeasons(ClothingItem item) {
  if (item.seasons.isNotEmpty) {
    return item.seasons.map((season) => season.trim().toLowerCase()).toSet();
  }
  return _tags(item).intersection({..._coldSeasons, ..._warmSeasons});
}

/// Insulation a garment adds to a look, from 0 (lightest) to 1 (heaviest).
double garmentInsulation(ClothingItem item) {
  final tags = _tags(item);
  var warmth = item.warmthLevel;
  if (warmth == 2) {
    // Warmth was left at its default, so lean on the reviewed type and tags.
    if (item.category == 'Outerwear' ||
        _heavyTypes.contains(item.garmentType) ||
        tags.contains('winter')) {
      warmth = 4;
    } else if (item.garmentType == 'T-Shirt' ||
        tags.contains('summer') ||
        tags.contains('linen')) {
      warmth = 1;
    }
  }
  final seasons = garmentSeasons(item);
  if (seasons.isNotEmpty) {
    if (seasons.every(_warmSeasons.contains)) warmth = math.min(warmth, 2);
    if (seasons.every(_coldSeasons.contains)) warmth = math.max(warmth, 3);
  }
  return (warmth - 1) / 4;
}

/// Insulation a look needs for a forecast, from 0 on a hot day to 1.9 when
/// freezing. The low counts because a look also has to cover the morning.
double neededInsulation(OutfitWeather weather, int comfortBias) {
  final shift = 3 * comfortBias;
  final feel = 0.7 * (weather.high + shift) + 0.3 * (weather.low + shift);
  return ((30 - feel) / 14).clamp(0.0, 1.9);
}

/// Seasons a garment must suit on a clearly cold or hot day. A mild day
/// leaves the choice open.
Set<String> _requiredSeasons(double needed) => switch (needed) {
  <= 0.25 => {'summer'},
  >= 0.85 => _coldSeasons,
  _ => const {},
};

// How much each slot contributes to how warm a look feels, and how much a
// piece that excludes the day's season counts against it.
const _insulationWeight = {
  'Tops': 1.0,
  'Dresses': 1.0,
  'Outerwear': 0.7,
  'Bottoms': 0.3,
  'Footwear': 0.15,
  'Headwear': 0.1,
  'Accessories': 0.1,
};
const _seasonWeight = {
  'Tops': 0.5,
  'Dresses': 0.5,
  'Outerwear': 0.4,
  'Bottoms': 0.25,
  'Footwear': 0.25,
  'Headwear': 0.1,
  'Accessories': 0.1,
};

/// How well a look suits a forecast, from 0 to 1. It is the closeness of the
/// look's insulation to what the forecast needs, reduced by every piece whose
/// seasons exclude the day.
double weatherFit(
  Iterable<ClothingItem> garments,
  OutfitWeather weather, {
  int comfortBias = 0,
}) {
  final needed = neededInsulation(weather, comfortBias);
  final required = _requiredSeasons(needed);
  var insulation = 0.0, offSeason = 0.0;
  for (final item in garments) {
    insulation +=
        (_insulationWeight[item.category] ?? 0) * garmentInsulation(item);
    final seasons = garmentSeasons(item);
    if (required.isNotEmpty &&
        seasons.isNotEmpty &&
        !seasons.any(required.contains)) {
      offSeason += _seasonWeight[item.category] ?? 0;
    }
  }
  return (1 - (insulation - needed).abs() / 1.5).clamp(0.0, 1.0) *
      (1 - offSeason).clamp(0.0, 1.0);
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
  final needed = weather == null
      ? null
      : neededInsulation(weather, preferences.comfortBias);
  final required = needed == null ? const <String>{} : _requiredSeasons(needed);
  bool suitsSeason(ClothingItem item) {
    final seasons = garmentSeasons(item);
    return required.isEmpty ||
        seasons.isEmpty ||
        seasons.any(required.contains);
  }

  double fit(List<ClothingItem> garments) =>
      weatherFit(garments, weather!, comfortBias: preferences.comfortBias);

  OutfitChoices pass(bool inSeasonOnly) {
    final pool = <String, List<ClothingItem>>{};
    for (final entry in eligible.entries) {
      pool[entry.key] = inSeasonOnly
          ? entry.value
                .where((item) => pinned.contains(item.id) || suitsSeason(item))
                .toList()
          : entry.value;
    }
    final target = needed?.clamp(0.0, 1.0);
    int priority(ClothingItem item) {
      final attrs = tags[item.id]!;
      return (matchesColor(item, preferences.preferredColors) ? 10 : 0) +
          (attrs.intersection(preferences.styles).isNotEmpty ? 8 : 0) +
          (target == null
              ? 0
              : (8 * (1 - (garmentInsulation(item) - target).abs())).round()) -
          (recentItems[item.id] ?? 0);
    }

    List<ClothingItem> slot(String category) {
      final choices = pool[category] ?? [];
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
    final range = weather == null
        ? ''
        : '${weather.low.round()}–${weather.high.round()}°C';
    String named(Iterable<ClothingItem> items) {
      final ordered = items.toList()
        ..sort((a, b) {
          final order = (_insulationWeight[b.category] ?? 0).compareTo(
            _insulationWeight[a.category] ?? 0,
          );
          return order == 0 ? a.name.compareTo(b.name) : order;
        });
      return [for (final item in ordered.take(2)) item.name].join(', ');
    }

    for (final base in [
      for (final dress in dresses) [dress],
      for (final top in tops)
        for (final bottom in bottoms) [top, bottom],
    ]) {
      for (final shoe in shoes) {
        final core = [...base, shoe];
        // A layer is added only when it brings the look closer to what the
        // forecast needs. The best-fitting candidate wins.
        ClothingItem? layer;
        if (outerwear.isNotEmpty) {
          if (pinned.contains(outerwear.first.id)) {
            layer = outerwear.first;
          } else if (needed != null) {
            var best = fit(core);
            for (final candidate in outerwear) {
              final candidateFit = fit([...core, candidate]);
              if (candidateFit > best) {
                best = candidateFit;
                layer = candidate;
              }
            }
          }
        }
        final garments = [
          ...core,
          ?layer,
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
        var thermal = 0.5;
        if (needed != null) {
          thermal = fit(garments);
          if (thermal >= 0.7 && garments.every(suitsSeason)) {
            if (needed >= 0.85) {
              final warm = garments.where(
                (item) => garmentInsulation(item) >= 0.5,
              );
              if (warm.isNotEmpty) {
                explanations[OutfitReason.weatherWarm] =
                    'Warm layers (${named(warm)}) suit the $range forecast.';
              }
            } else if (needed <= 0.25) {
              final light = garments.where(
                (item) => garmentInsulation(item) <= 0.25,
              );
              if (light.isNotEmpty) {
                explanations[OutfitReason.weatherLight] =
                    'Light pieces (${named(light)}) suit the $range forecast.';
              }
            }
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

  // A clearly cold or hot day first uses only pieces that suit its season. If
  // that leaves no complete look, every piece is allowed and the reason says so.
  final suited = required.isEmpty ? null : pass(true);
  if (suited == null) return pass(false);
  if (suited.options.isNotEmpty) return suited;
  // Only the relaxed pass can say what the wardrobe is really missing.
  final fallback = pass(false);
  if (fallback.options.isEmpty) return fallback;
  final lacking = [
    for (final category in const [
      'Tops',
      'Dresses',
      'Bottoms',
      'Footwear',
      'Headwear',
    ])
      if (category != 'Headwear' || wantsHeadwear)
        if (eligible[category] case final items?
            when items.isNotEmpty && items.every((item) => !suitsSeason(item)))
          category.toLowerCase(),
  ];
  final gap =
      'Your wardrobe has no ${needed! >= 0.85 ? 'cold' : 'warm'}-weather ${lacking.isEmpty ? 'pieces' : lacking.join(' or ')}, so this look uses pieces from other seasons.';
  return (
    options: [
      for (final look in fallback.options)
        (
          outfit: look.outfit,
          reasons: List.unmodifiable([gap, ...look.reasons]),
          reasonCodes: List.unmodifiable([
            OutfitReason.seasonGap,
            ...look.reasonCodes,
          ]),
          score: look.score,
          recency: look.recency,
        ),
    ],
    message: fallback.message,
  );
}
