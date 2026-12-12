import 'dart:convert';
import 'dart:typed_data';

import 'package:sembast/blob.dart';
import 'package:sembast/sembast.dart';

import 'package:uuid/uuid.dart';

import '../features/recommendations/outfit_engine.dart';
import '../features/weather/style_preferences_model.dart';
import 'demo.dart';
import 'wardrobe_sync.dart';

String localDay(DateTime day) => day.toIso8601String().split('T').first;

class WardrobeProblem implements Exception {
  const WardrobeProblem(this.message);
  final String message;
}

class WardrobeSnapshot implements WardrobeRepository, OutfitRepository {
  WardrobeSnapshot(
    List<ClothingItem> garments,
    List<Outfit> looks,
    Map<String, String> plans,
    Map<String, Set<String>> history,
  ) : _garments = List.unmodifiable(garments),
      outfits = List.unmodifiable(looks),
      _plans = Map.unmodifiable(plans),
      _history = Map.unmodifiable(
        history.map((id, days) => MapEntry(id, Set<String>.unmodifiable(days))),
      );

  final List<ClothingItem> _garments;
  @override
  final List<Outfit> outfits;
  final Map<String, String> _plans;
  final Map<String, Set<String>> _history;

  @override
  List<ClothingItem> get items => List.unmodifiable(
    _garments.map(
      (item) => item.copyWith(wearCount: _history[item.id]?.length ?? 0),
    ),
  );

  List<String> wornDates(String id) =>
      (_history[id]?.toList() ?? [])..sort((a, b) => b.compareTo(a));

  int monthlyWearCount(String id, DateTime reference) {
    final prefix =
        '${reference.year.toString().padLeft(4, '0')}-${reference.month.toString().padLeft(2, '0')}-';
    return _history[id]?.where((d) => d.startsWith(prefix)).length ?? 0;
  }

  List<Outfit> get favoriteOutfits =>
      outfits.where((outfit) => outfit.isFavorite).toList();

  bool isScheduledOn(DateTime day, String outfitId) =>
      _plans[localDay(day)] == outfitId;

  @override
  Outfit? byId(String id) =>
      outfits.where((outfit) => outfit.id == id).firstOrNull;
  @override
  Outfit? forDate(DateTime day) => byId(_plans[localDay(day)] ?? '');

  List<Outfit> rankedOutfits(DateTime date, {OutfitWeather? weather}) =>
      _rankedOutfits(date, _plans, weather);

  List<Outfit> _rankedOutfits(
    DateTime date,
    Map<String, String> plans,
    OutfitWeather? weather,
  ) {
    final garments = {for (final item in _garments) item.id: item};
    final priorDates = [
      for (var n = 1; n <= 7; n++)
        localDay(DateTime(date.year, date.month, date.day - n)),
    ];
    final recentLooks = [
      for (final day in priorDates)
        if (byId(plans[day] ?? '') case final outfit?)
          (outfit.pieces.map((piece) => piece.itemId).toSet(), day),
    ];
    final ranked = <({Outfit outfit, int score})>[];
    for (final outfit in outfits) {
      final ids = outfit.pieces.map((piece) => piece.itemId).toSet();
      if (ids.isEmpty || !ids.every(garments.containsKey)) continue;
      var score = 0;
      for (var index = 0; index < priorDates.length; index++) {
        final day = priorDates[index];
        final woreTogether = ids.every(
          (id) => _history[id]?.contains(day) == true,
        );
        final plannedTogether = recentLooks.any(
          (look) =>
              look.$2 == day &&
              look.$1.length == ids.length &&
              look.$1.containsAll(ids),
        );
        if (woreTogether || plannedTogether) score -= (7 - index) * 100;
      }
      if (weather != null) {
        final hasWarmPiece = ids.any((id) {
          final item = garments[id]!;
          return item.category == 'Outerwear' ||
              item.tags.any((tag) => tag.toLowerCase() == 'winter');
        });
        if (weather.high >= 27 && !hasWarmPiece) score += 50;
        if (weather.high <= 18 && hasWarmPiece) score += 50;
      }
      ranked.add((outfit: outfit, score: score));
    }
    ranked.sort((a, b) {
      final byScore = b.score.compareTo(a.score);
      return byScore == 0 ? a.outfit.id.compareTo(b.outfit.id) : byScore;
    });
    return [for (final entry in ranked) entry.outfit];
  }

  OutfitChoices suggestions(
    DateTime date, {
    OutfitWeather? weather,
    StylePreferences preferences = const StylePreferences(),
    Set<String> pinned = const {},
    Set<String> excluded = const {},
  }) {
    final recentItems = <String, int>{};
    final combinations = <String, int>{};
    for (var offset = 1; offset <= preferences.restDays; offset++) {
      final key = localDay(DateTime(date.year, date.month, date.day - offset));
      final planned = byId(_plans[key] ?? '');
      final worn = _history.entries
          .where((e) => e.value.contains(key))
          .map((e) => e.key);
      final scheduled =
          planned?.pieces.map((p) => p.itemId) ?? const <String>[];
      if (planned != null) {
        combinations.putIfAbsent(
          compositionKey(scheduled),
          () => preferences.restDays + 1 - offset,
        );
      }
      if (worn.isNotEmpty) {
        combinations.putIfAbsent(
          compositionKey(worn),
          () => preferences.restDays + 1 - offset,
        );
      }
      for (final id in {...scheduled, ...worn}) {
        recentItems.putIfAbsent(id, () => preferences.restDays + 1 - offset);
      }
    }
    return recommendOutfits(
      _garments,
      weather: weather,
      preferences: preferences,
      pinned: pinned,
      excluded: excluded,
      recentItems: recentItems,
      recentCombinations: combinations,
    );
  }

  // Reuse an identical saved look, including its user-edited name. A user may
  // have edited an earlier generated look while retaining its original ID.
  Outfit resolveSuggestion(Outfit suggestion) {
    final key = compositionKey(suggestion.pieces.map((p) => p.itemId));
    for (final look in outfits) {
      if (compositionKey(look.pieces.map((p) => p.itemId)) == key) return look;
    }
    return byId(suggestion.id) == null
        ? suggestion
        : Outfit(const Uuid().v4(), suggestion.name, suggestion.pieces);
  }

  ({WardrobeSnapshot snapshot, int filled}) planGeneratedDays(
    DateTime start,
    Map<String, OutfitWeather> forecast,
    StylePreferences preferences,
  ) {
    var current = this;
    var filled = 0;
    for (var offset = 0; offset < 10; offset++) {
      final date = DateTime(start.year, start.month, start.day + offset);
      final key = localDay(date);
      if (current._plans.containsKey(key)) continue;
      final best = current
          .suggestions(date, weather: forecast[key], preferences: preferences)
          .options
          .firstOrNull;
      if (best == null) continue;
      final outfit = current.resolveSuggestion(best.outfit);
      current = WardrobeSnapshot(
        _garments,
        [...current.outfits, if (current.byId(outfit.id) == null) outfit],
        {...current._plans, key: outfit.id},
        _history,
      );
      filled++;
    }
    return (snapshot: current, filled: filled);
  }

  factory WardrobeSnapshot.fromMap(Map<String, Object?> data) =>
      WardrobeSnapshot(
        [
          for (final item in (data['items'] as List).cast<Map>())
            ClothingItem(
              item['id'] as String,
              item['name'] as String,
              item['description'] as String,
              item['category'] as String,
              item['color'] as String,
              List<String>.unmodifiable(item['tags'] as List),
              0,
              hasPhoto: item['photo'] as bool,
              assetPath: item['asset'] as String?,
              purchasePrice: _decodePrice(item),
              garmentType: item['garmentType'] as String?,
              seasons: List<String>.unmodifiable(
                (item['seasons'] as List?)?.whereType<String>() ?? const [],
              ),
              style: item['style'] as String? ?? 'Casual',
              pattern: item['pattern'] as String? ?? 'Solid',
              warmthLevel: (item['warmthLevel'] as int? ?? 2).clamp(1, 5),
            ),
        ],
        [
          for (final look in (data['outfits'] as List).cast<Map>())
            Outfit(
              look['id'] as String,
              look['name'] as String,
              List.unmodifiable([
                for (final piece in (look['pieces'] as List).cast<Map>())
                  OutfitPiece(piece['slot'] as String, piece['item'] as String),
              ]),
              isFavorite: look['favorite'] as bool? ?? false,
              style: look['style'] as String? ?? 'casual',
              source: look['source'] as String? ?? 'manual',
            ),
        ],
        Map<String, String>.from(data['plans'] as Map),
        (data['history'] as Map).map(
          (id, days) => MapEntry(id as String, Set<String>.from(days as List)),
        ),
      );

  static PurchasePrice? _decodePrice(Map item) {
    if (item['priceCents'] == null && item['currency'] == null) return null;
    return PurchasePrice.fromCents(
          item['priceCents'] as int?,
          item['currency'] as String?,
        ) ??
        (throw const FormatException('Invalid purchase price.'));
  }

  Map<String, Object?> toMap() => {
    'items': [
      for (final item in _garments)
        {
          'id': item.id,
          'name': item.name,
          'description': item.description,
          'category': item.category,
          'color': item.primaryColorHex,
          'tags': item.tags,
          'photo': item.hasPhoto,
          'asset': item.assetPath,
          if (item.garmentType != null) 'garmentType': item.garmentType,
          if (item.seasons.isNotEmpty) 'seasons': item.seasons,
          if (item.style != 'Casual') 'style': item.style,
          if (item.pattern != 'Solid') 'pattern': item.pattern,
          if (item.warmthLevel != 2) 'warmthLevel': item.warmthLevel,
          if (item.purchasePrice case final price?) ...{
            'priceCents': price.cents,
            'currency': price.currency,
          },
        },
    ],
    'outfits': [
      for (final look in outfits)
        {
          'id': look.id,
          'name': look.name,
          if (look.isFavorite) 'favorite': true,
          if (look.style != 'casual') 'style': look.style,
          if (look.source != 'manual') 'source': look.source,
          'pieces': [
            for (final piece in look.pieces)
              {'slot': piece.slot, 'item': piece.itemId},
          ],
        },
    ],
    'plans': _plans,
    'history': _history.map((id, days) => MapEntry(id, days.toList())),
  };
}

abstract interface class WardrobeStorage {
  Future<WardrobeSnapshot> initialize(DateTime today);

  /// Re-reads storage so another device's committed changes become visible.
  Future<void> refresh();
  Stream<WardrobeSnapshot> watch();
  Stream<SyncStatus> get syncStatus;
  Stream<Uint8List?> watchPhoto(String id, {bool thumbnail = false});
  Future<Map<String, Object?>> readBackup();
  Future<WardrobeSnapshot> restoreBackup(Map<String, Object?> backup);
  Future<WardrobeSnapshot> saveGarment(
    ClothingItem item, {
    bool edit = false,
    Uint8List? photo,
    ({String cutout, String thumbnail})? reviewedMedia,
  });
  Future<WardrobeSnapshot> deleteGarment(String id);
  Future<WardrobeSnapshot> saveOutfit(Outfit outfit, {bool edit = false});
  Future<WardrobeSnapshot> toggleFavoriteOutfit(String id);
  Future<WardrobeSnapshot> deleteOutfit(String id);
  Future<WardrobeSnapshot> schedule(
    DateTime day,
    String? outfitId, {
    required String? expected,
  });
  Future<WardrobeSnapshot> wear(String id, DateTime day);
  Future<WardrobeSnapshot> wearOutfit(
    String outfitId,
    DateTime day, {
    bool scheduleForDay = true,
  });
  Future<int> fillOpenDays(
    DateTime start,
    Map<String, OutfitWeather> forecast, {
    StylePreferences preferences = const StylePreferences(),
  });
}

class LocalWardrobe implements WardrobeStorage {
  LocalWardrobe(this._db);
  final Database _db;
  static final _state = stringMapStoreFactory.store('wardrobe').record('v1');
  static final _photos = StoreRef<String, Blob>('photos');
  static Future<void> stage(Database db, Map<String, Object?> data) =>
      _state.put(db, data);
  static const maxPhotoBytes = 5 * 1024 * 1024;
  static const _maxBackupPhotoBytes = 24 * 1024 * 1024;

  @override
  Future<WardrobeSnapshot> initialize(DateTime today) =>
      _db.transaction((transaction) async {
        final saved = await _state.get(transaction);
        if (saved != null) return WardrobeSnapshot.fromMap(saved);
        const pieces = DemoWardrobe();
        const looks = DemoOutfits();
        final plans = {localDay(today): looks.outfits.first.id};
        for (var offset = 0; offset < 34; offset++) {
          final day = DateTime(
            demoToday.year,
            demoToday.month,
            demoToday.day + offset,
          );
          final outfit = looks.forDate(day);
          if (outfit != null) plans[localDay(day)] = outfit.id;
        }
        final workspace = WardrobeSnapshot(pieces.items, looks.outfits, plans, {
          for (final item in pieces.items)
            item.id: {
              for (var i = 1; i <= item.wearCount; i++)
                localDay(
                  DateTime(demoToday.year, demoToday.month, demoToday.day - i),
                ),
            },
        });
        await _state.put(transaction, workspace.toMap());
        return workspace;
      });

  @override
  Stream<SyncStatus> get syncStatus => Stream.value(const SyncStatus.local());

  @override
  Future<void> refresh() async {}

  @override
  Stream<WardrobeSnapshot> watch() => _state
      .onSnapshot(_db)
      .map((record) => WardrobeSnapshot.fromMap(record!.value));

  Future<WardrobeSnapshot> _change(
    Future<WardrobeSnapshot> Function(WardrobeSnapshot, Transaction) change,
  ) => _db.transaction((transaction) async {
    final current = WardrobeSnapshot.fromMap((await _state.get(transaction))!);
    final next = await change(current, transaction);
    await _state.put(transaction, next.toMap());
    return next;
  });

  @override
  Stream<Uint8List?> watchPhoto(String id, {bool thumbnail = false}) =>
      _photos.record(id).onSnapshot(_db).map((record) => record?.value.bytes);

  @override
  Future<Map<String, Object?>> readBackup() => _db.transaction((
    transaction,
  ) async {
    final wardrobe = (await _state.get(transaction))!;
    final photos = <String, String>{};
    var totalBytes = 0;
    for (final item in WardrobeSnapshot.fromMap(wardrobe)._garments) {
      if (!item.hasPhoto) continue;
      final photo = await _photos.record(item.id).get(transaction);
      if (photo == null) {
        throw const WardrobeProblem('A garment photo is missing.');
      }
      totalBytes += photo.bytes.length;
      if (totalBytes > _maxBackupPhotoBytes) {
        throw const WardrobeProblem('The wardrobe is too large to back up.');
      }
      photos[item.id] = base64Encode(photo.bytes);
    }
    return {'wardrobe': wardrobe, 'photos': photos};
  });

  @override
  Future<WardrobeSnapshot> restoreBackup(Map<String, Object?> backup) async {
    final rawWardrobe = Map<String, Object?>.from(backup['wardrobe'] as Map);
    final rawPhotos = Map<String, String>.from(backup['photos'] as Map);
    final restored = WardrobeSnapshot.fromMap(rawWardrobe);
    final categories = <String, String>{};
    final photos = <String, Uint8List>{};
    final assetPaths = const DemoWardrobe().items
        .map((item) => item.imagePath)
        .toSet();
    final idPattern = RegExp(r'^[a-zA-Z0-9_-]{1,128}$');
    final outfitIds = <String>{};
    const invalid = WardrobeProblem(
      'This backup contains invalid wardrobe data.',
    );
    var totalBytes = 0;
    for (final item in restored._garments) {
      if (categories.containsKey(item.id) ||
          !idPattern.hasMatch(item.id) ||
          item.name.trim().isEmpty ||
          !categoryBySlot.containsValue(item.category) ||
          !clothingColorPattern.hasMatch(item.primaryColorHex)) {
        throw invalid;
      }
      categories[item.id] = item.category;
      if (item.hasPhoto) {
        final photo = base64Decode(rawPhotos[item.id] ?? '');
        totalBytes += photo.length;
        if (photo.isEmpty ||
            photo.length > maxPhotoBytes ||
            totalBytes > _maxBackupPhotoBytes) {
          throw invalid;
        }
        photos[item.id] = photo;
      } else if (!assetPaths.contains(item.imagePath)) {
        throw invalid;
      }
    }
    for (final outfit in restored.outfits) {
      if (!idPattern.hasMatch(outfit.id) || !outfitIds.add(outfit.id)) {
        throw invalid;
      }
      _validateOutfit(outfit, categories);
    }
    bool validDate(String value) {
      final date = DateTime.tryParse(value);
      return date != null && localDay(date) == value;
    }

    if (photos.length != rawPhotos.length ||
        restored._plans.entries.any(
          (plan) => !validDate(plan.key) || !outfitIds.contains(plan.value),
        ) ||
        restored._history.entries.any(
          (history) =>
              !categories.containsKey(history.key) ||
              history.value.any((date) => !validDate(date)),
        )) {
      throw invalid;
    }
    return _db.transaction((transaction) async {
      await _photos.delete(transaction);
      for (final photo in photos.entries) {
        await _photos.record(photo.key).put(transaction, Blob(photo.value));
      }
      await _state.put(transaction, restored.toMap());
      return restored;
    });
  }

  @override
  Future<WardrobeSnapshot> saveGarment(
    ClothingItem item, {
    bool edit = false,
    Uint8List? photo,
    ({String cutout, String thumbnail})? reviewedMedia,
  }) => _change((current, transaction) async {
    final previous = current._garments
        .where((garment) => garment.id == item.id)
        .firstOrNull;
    if (edit != (previous != null)) {
      throw const WardrobeProblem(
        'This item has changed. Open the wardrobe and try again.',
      );
    }
    if (item.name.trim().isEmpty ||
        !categoryBySlot.containsValue(item.category) ||
        !clothingColorPattern.hasMatch(item.primaryColorHex)) {
      throw const WardrobeProblem('Enter a name, category and valid color.');
    }
    if (previous != null &&
        previous.category != item.category &&
        current.outfits.any(
          (look) => look.pieces.any((piece) => piece.itemId == item.id),
        )) {
      throw const WardrobeProblem(
        'Remove this garment from its outfits before changing its category.',
      );
    }
    if (photo != null) {
      if (!item.hasPhoto || photo.isEmpty || photo.length > maxPhotoBytes) {
        throw const WardrobeProblem('Choose an image under 5 MB.');
      }
      await _photos.record(item.id).put(transaction, Blob(photo));
    } else if (item.hasPhoto && previous?.hasPhoto != true ||
        !item.hasPhoto &&
            !const DemoWardrobe().items.any(
              (seed) => seed.imagePath == item.imagePath,
            )) {
      throw const WardrobeProblem('Choose an image for this garment.');
    }
    if (!item.hasPhoto && previous?.hasPhoto == true) {
      await _photos.record(item.id).delete(transaction);
    }
    return WardrobeSnapshot(
      [
        if (!edit) item,
        for (final garment in current._garments)
          garment.id == item.id ? item : garment,
      ],
      current.outfits,
      current._plans,
      current._history,
    );
  });

  @override
  Future<WardrobeSnapshot> deleteGarment(String id) => _change((
    current,
    transaction,
  ) async {
    final dependent = {
      for (final look in current.outfits)
        if (look.pieces.any((piece) => piece.itemId == id)) look.id,
    };
    await _photos.record(id).delete(transaction);
    return WardrobeSnapshot(
      current._garments.where((item) => item.id != id).toList(),
      current.outfits.where((look) => !dependent.contains(look.id)).toList(),
      Map.of(current._plans)
        ..removeWhere((_, outfitId) => dependent.contains(outfitId)),
      Map.of(current._history)..remove(id),
    );
  });

  @override
  Future<WardrobeSnapshot> saveOutfit(Outfit outfit, {bool edit = false}) =>
      _change((current, _) async {
        final categories = {
          for (final item in current._garments) item.id: item.category,
        };
        _validateOutfit(outfit, categories);
        if (edit != (current.byId(outfit.id) != null)) {
          throw const WardrobeProblem(
            'This outfit has changed. Open it again to continue.',
          );
        }
        return WardrobeSnapshot(
          current._garments,
          [
            if (!edit) outfit,
            for (final look in current.outfits)
              look.id == outfit.id ? outfit : look,
          ],
          current._plans,
          current._history,
        );
      });

  static void _validateOutfit(Outfit outfit, Map<String, String> categories) {
    final slots = outfit.pieces.map((piece) => piece.slot).toSet();
    final ids = outfit.pieces.map((piece) => piece.itemId).toSet();
    final separates =
        slots.contains('Top') &&
        slots.contains('Bottom') &&
        !slots.contains('Dress');
    final dress =
        slots.contains('Dress') &&
        !slots.contains('Top') &&
        !slots.contains('Bottom');
    if (outfit.name.trim().isEmpty ||
        (!separates && !dress) ||
        !slots.contains('Footwear') ||
        slots.length != outfit.pieces.length ||
        ids.length != outfit.pieces.length ||
        outfit.pieces.any(
          (piece) =>
              !categoryBySlot.containsKey(piece.slot) ||
              categories[piece.itemId] != categoryBySlot[piece.slot],
        )) {
      throw const WardrobeProblem(
        'Choose a top and bottom or a dress, plus footwear. Each piece must match its slot.',
      );
    }
  }

  @override
  Future<WardrobeSnapshot> deleteOutfit(String id) => _change(
    (current, _) async => WardrobeSnapshot(
      current._garments,
      current.outfits.where((look) => look.id != id).toList(),
      Map.of(current._plans)..removeWhere((_, outfitId) => outfitId == id),
      current._history,
    ),
  );

  @override
  Future<WardrobeSnapshot> schedule(
    DateTime day,
    String? outfitId, {
    required String? expected,
  }) => _change((current, _) async {
    final key = localDay(day);
    final plans = Map.of(current._plans);
    if (plans[key] != expected) {
      throw const WardrobeProblem(
        'The plan changed. Review the current outfit and try again.',
      );
    }
    if (outfitId == null) {
      plans.remove(key);
    } else {
      if (current.byId(outfitId) == null) {
        throw const WardrobeProblem('This outfit is no longer available.');
      }
      plans[key] = outfitId;
    }
    return WardrobeSnapshot(
      current._garments,
      current.outfits,
      plans,
      current._history,
    );
  });

  @override
  Future<int> fillOpenDays(
    DateTime start,
    Map<String, OutfitWeather> forecast, {
    StylePreferences preferences = const StylePreferences(),
  }) => _db.transaction((transaction) async {
    final current = WardrobeSnapshot.fromMap((await _state.get(transaction))!);
    final result = current.planGeneratedDays(start, forecast, preferences);
    if (result.filled > 0) {
      await _state.put(transaction, result.snapshot.toMap());
    }
    return result.filled;
  });

  @override
  Future<WardrobeSnapshot> wear(String id, DateTime day) =>
      _change((current, _) async {
        if (!current._garments.any((item) => item.id == id)) {
          throw const WardrobeProblem('This item is no longer available.');
        }
        return WardrobeSnapshot(
          current._garments,
          current.outfits,
          current._plans,
          {
            ...current._history,
            id: {...?current._history[id], localDay(day)},
          },
        );
      });

  @override
  Future<WardrobeSnapshot> toggleFavoriteOutfit(String id) => _change((
    current,
    _,
  ) async {
    final target = current.byId(id);
    if (target == null) {
      throw const WardrobeProblem('This outfit is no longer available.');
    }
    return WardrobeSnapshot(
      current._garments,
      [
        for (final look in current.outfits)
          look.id == id ? look.copyWith(isFavorite: !look.isFavorite) : look,
      ],
      current._plans,
      current._history,
    );
  });

  @override
  Future<WardrobeSnapshot> wearOutfit(
    String outfitId,
    DateTime day, {
    bool scheduleForDay = true,
  }) => _change((current, _) async {
    final outfit = current.byId(outfitId);
    if (outfit == null) {
      throw const WardrobeProblem('This outfit is no longer available.');
    }
    final garments = {for (final item in current._garments) item.id: item};
    final dayKey = localDay(day);
    final history = {
      for (final entry in current._history.entries)
        entry.key: Set<String>.from(entry.value),
    };
    for (final piece in outfit.pieces) {
      if (!garments.containsKey(piece.itemId)) {
        throw const WardrobeProblem(
          'This outfit uses pieces missing from your wardrobe.',
        );
      }
      history.putIfAbsent(piece.itemId, () => <String>{}).add(dayKey);
    }
    final plans = Map.of(current._plans);
    if (scheduleForDay) {
      plans[dayKey] = outfitId;
    }
    return WardrobeSnapshot(current._garments, current.outfits, plans, history);
  });
}
