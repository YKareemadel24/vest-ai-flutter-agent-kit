import 'dart:async';

import 'package:ai_wardrobe_app/data/demo.dart';
import 'package:ai_wardrobe_app/data/wardrobe_providers.dart';
import 'package:ai_wardrobe_app/features/intake/data/clothing_photos.dart';
import 'package:ai_wardrobe_app/features/intake/data/clothing_processing.dart';
import 'package:ai_wardrobe_app/features/intake/data/garment_cutout.dart';
import 'package:ai_wardrobe_app/features/update/application/update_controller.dart';
import 'package:ai_wardrobe_app/features/weather/wardrobe_weather.dart';
import 'package:ai_wardrobe_app/main.dart';
import 'package:ai_wardrobe_app/features/onboarding/welcome_guide.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sembast/sembast_memory.dart';

/// A store that answers whatever a test arranges and remembers what was asked.
class FakeUpdateService implements UpdateService {
  FakeUpdateService({bool supported = false, this.report = const UpToDate()})
    : _onStore = supported;

  final bool _onStore;

  @override
  bool get supported => _onStore;
  UpdateReport report;

  Completer<UpdateReport>? pendingCheck;
  UpdateOutcome outcome = UpdateOutcome.accepted;
  int checks = 0;
  final downloads = <UpdateOffer>[];
  final restarts = <UpdateOffer>[];
  final storeFlows = <UpdateOffer>[];
  final progress = StreamController<InstallState>.broadcast();

  @override
  Future<UpdateReport> check() {
    checks++;
    return pendingCheck?.future ?? Future.value(report);
  }

  @override
  Future<UpdateOutcome> download(UpdateOffer offer) async {
    downloads.add(offer);
    return outcome;
  }

  @override
  Stream<InstallState> get installs => progress.stream;

  @override
  Future<UpdateOutcome> restart(UpdateOffer offer) async {
    restarts.add(offer);
    return outcome;
  }

  @override
  Future<UpdateOutcome> updateNow(UpdateOffer offer) async {
    storeFlows.add(offer);
    return outcome;
  }
}

Widget testApp({
  DateTime? today,
  ClothingPhotos? photos,
  ClothingProcessing? processing,
  WeatherCity? city,
  WeatherRepository? weather,
  UpdateService? updates,
}) => ProviderScope(
  overrides: [
    guideSeenProvider.overrideWith((_) async => true),
    databaseProvider.overrideWith((ref) async {
      final db = await newDatabaseFactoryMemory().openDatabase('test');
      ref.onDispose(db.close);
      return db;
    }),
    clockProvider.overrideWithValue(() => today ?? demoToday),
    if (photos != null) clothingPhotosProvider.overrideWithValue(photos),
    if (processing != null) ...[
      clothingProcessingProvider.overrideWithValue(processing),
      garmentCutoutProvider.overrideWithValue((_) async => null),
    ],
    if (city != null)
      weatherCityProvider.overrideWith((ref) => Stream.value(city)),
    if (weather != null) weatherRepositoryProvider.overrideWithValue(weather),
    // Tests never reach a store, so no launch check runs unless one asks.
    updateServiceProvider.overrideWithValue(updates ?? FakeUpdateService()),
  ],
  child: const WardrobeApp(),
);
