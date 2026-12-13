import 'package:ai_wardrobe_app/data/demo.dart';
import 'package:ai_wardrobe_app/data/wardrobe_providers.dart';
import 'package:ai_wardrobe_app/features/intake/data/clothing_photos.dart';
import 'package:ai_wardrobe_app/features/intake/data/clothing_processing.dart';
import 'package:ai_wardrobe_app/features/intake/data/garment_cutout.dart';
import 'package:ai_wardrobe_app/features/weather/wardrobe_weather.dart';
import 'package:ai_wardrobe_app/main.dart';
import 'package:ai_wardrobe_app/features/onboarding/welcome_guide.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sembast/sembast_memory.dart';

Widget testApp({
  DateTime? today,
  ClothingPhotos? photos,
  ClothingProcessing? processing,
  WeatherCity? city,
  WeatherRepository? weather,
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
  ],
  child: const WardrobeApp(),
);
