import 'dart:io';
import 'dart:typed_data';

import 'package:ai_wardrobe_app/core/theme.dart';
import 'package:ai_wardrobe_app/data/demo.dart';
import 'package:ai_wardrobe_app/data/local_wardrobe.dart';
import 'package:ai_wardrobe_app/data/wardrobe_providers.dart';
import 'package:ai_wardrobe_app/features/backup/data/wardrobe_backup.dart';
import 'package:ai_wardrobe_app/features/intake/data/clothing_photos.dart';
import 'package:ai_wardrobe_app/features/weather/style_preferences.dart';
import 'package:ai_wardrobe_app/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sembast/sembast_memory.dart' hide Finder;

import 'test_app.dart';

class _SamplePhotoPicker extends ClothingPhotos {
  @override
  Future<Uint8List?> pick({required bool camera}) async =>
      File('assets/demo/pink-tee.png').readAsBytesSync();
}

Future<void> _tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'home shows Vest AI header, cycles suggestions, and toggles favorites to Favorites screen',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(394, 852));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(testApp());
      await tester.pumpAndSettle();

      expect(find.text('Vest AI'), findsOneWidget);
      expect(find.text("Today's Outfit"), findsOneWidget);
      expect(find.byTooltip('Favorites'), findsOneWidget);

      // Cycle next outfit suggestion via the right chevron button on the card.
      await _tapVisible(tester, find.byTooltip('Next outfit'));
      expect(find.text('Suggested outfit'), findsOneWidget);

      // Open Favorites screen and verify starter favorite outfits + piece counts.
      await _tapVisible(tester, find.byTooltip('Favorites'));
      expect(find.text('Favorites'), findsOneWidget);
      expect(find.text('3 pieces'), findsNWidgets(2));

      // Remove one outfit from favorites and verify only 1 favorite remains.
      await _tapVisible(tester, find.byTooltip('Remove from favorites').first);
      expect(find.text('3 pieces'), findsOneWidget);

      // Open the remaining favorite into Outfit Details.
      await _tapVisible(tester, find.text('3 pieces'));
      expect(find.text('Outfit Details'), findsOneWidget);
      expect(find.text('All Pieces'), findsOneWidget);
    },
  );

  testWidgets(
    'outfit details shows Planned badge, All Pieces, and Wear Today logs wears for all pieces',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(394, 852));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(testApp());
      await tester.pumpAndSettle();

      await _tapVisible(tester, find.text('View Outfit Details'));
      expect(find.text('Planned'), findsOneWidget);
      expect(find.text('All Pieces'), findsOneWidget);
      expect(find.text('Wear Today'), findsOneWidget);

      final container = ProviderScope.containerOf(
        tester.element(find.byType(WardrobeApp)),
      );
      final outfit = container
          .read(outfitRepositoryProvider)
          .forDate(demoToday)!;
      final beforeCounts = {
        for (final piece in outfit.pieces)
          piece.itemId: container
              .read(wardrobeProvider)
              .firstWhere((item) => item.id == piece.itemId)
              .wearCount,
      };

      await _tapVisible(tester, find.text('Wear Today'));
      final snapshot = container.read(wardrobeSnapshotProvider).requireValue;
      for (final piece in outfit.pieces) {
        final after = snapshot.items
            .firstWhere((item) => item.id == piece.itemId)
            .wearCount;
        expect(after, beforeCounts[piece.itemId]! + 1);
      }
      expect(snapshot.isScheduledOn(demoToday, outfit.id), isTrue);
    },
  );

  testWidgets(
    'wardrobe shows monthly wear counts, multi-filters by season/style, and opens Item Details bento grid',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(394, 852));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(testApp());
      await tester.pumpAndSettle();

      await _tapVisible(tester, find.byTooltip('Wardrobe'));
      expect(find.textContaining('this month'), findsWidgets);

      // Filter by Season = Winter and Style = Formal -> Tailored trousers.
      await _tapVisible(tester, find.byTooltip('Filter by category'));
      await _tapVisible(tester, find.text('Winter'));
      await _tapVisible(tester, find.text('Formal'));
      await _tapVisible(tester, find.text('Apply filters'));

      expect(find.text('Tailored trousers'), findsOneWidget);
      expect(find.text('Rose T-shirt'), findsNothing);

      await _tapVisible(tester, find.text('Tailored trousers'));
      expect(find.text('Item Details'), findsOneWidget);
      expect(find.text('Category'), findsOneWidget);
      expect(find.text('Trousers'), findsOneWidget);
      expect(find.text('Color'), findsOneWidget);
      expect(find.text('#444347'), findsOneWidget);
      expect(find.text('Seasons'), findsOneWidget);
      expect(find.text('Autumn, Winter, Spring'), findsOneWidget);
      expect(find.text('Style'), findsOneWidget);
      expect(find.text('Formal'), findsOneWidget);
      expect(find.text('Pattern'), findsOneWidget);
      expect(find.text('Solid'), findsOneWidget);
      expect(find.text('Warmth Level'), findsOneWidget);
      expect(find.text('Pairing Note'), findsOneWidget);
    },
  );

  testWidgets(
    'review piece saves rich garment metadata and theme selector persists chosen palette',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(394, 852));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(testApp(photos: _SamplePhotoPicker()));
      await tester.pumpAndSettle();

      // Switch theme in Settings -> Sage Meadow.
      await _tapVisible(tester, find.byTooltip('Settings'));
      expect(find.text('Appearance & Theme'), findsOneWidget);
      await _tapVisible(tester, find.text('Sage Meadow'));
      final container = ProviderScope.containerOf(
        tester.element(find.byType(WardrobeApp)),
      );
      expect(container.read(stylePreferencesProvider).value?.themeId, 'sage');
      final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
      expect(app.theme?.extension<VestColors>()?.paletteId, 'sage');
      await tester.pageBack();
      await tester.pumpAndSettle();

      // Add a garment with piece type, season, style, pattern, warmth, and pairing note.
      await _tapVisible(tester, find.byTooltip('Add'));
      await _tapVisible(tester, find.text('Choose from Photos'));
      expect(find.text('Review Piece'), findsOneWidget);
      expect(
        find.text('Tap here to edit piece details manually'),
        findsOneWidget,
      );

      await tester.enterText(
        find.byType(TextFormField).first,
        'Ribbed pink cardigan',
      );
      await _tapVisible(tester, find.text('Cardigan'));
      await _tapVisible(tester, find.text('Winter'));
      await _tapVisible(tester, find.text('Formal'));
      await _tapVisible(tester, find.text('Striped'));
      await _tapVisible(tester, find.text('4'));
      await _tapVisible(tester, find.text('Save item'));

      final saved = container
          .read(wardrobeProvider)
          .firstWhere((item) => item.name == 'Ribbed pink cardigan');
      expect(saved.category, 'Tops');
      expect(saved.garmentType, 'Cardigan');
      expect(saved.seasons, contains('Winter'));
      expect(saved.style, 'Formal');
      expect(saved.pattern, 'Striped');
      expect(saved.warmthLevel, 4);
    },
  );

  test('encrypted backup and restore preserves rich garment attributes and outfit favorites', () async {
    final factory = newDatabaseFactoryMemory();
    final sourceDb = await factory.openDatabase('rich-source');
    final targetDb = await factory.openDatabase('rich-target');
    addTearDown(sourceDb.close);
    addTearDown(targetDb.close);
    final day = DateTime(2026, 11, 24);
    final source = LocalWardrobe(sourceDb);
    final target = LocalWardrobe(targetDb);
    await source.initialize(day);
    await target.initialize(day);

    const richItem = ClothingItem(
      'cardigan-1',
      'Pink cardigan',
      'Pairs well with light-wash denim.',
      'Tops',
      '#F0C0D8',
      ['casual'],
      0,
      hasPhoto: true,
      garmentType: 'Cardigan',
      seasons: ['Autumn', 'Spring'],
      style: 'Casual',
      pattern: 'Striped',
      warmthLevel: 4,
    );
    await source.saveGarment(richItem, photo: Uint8List.fromList([1, 2, 3]));
    await source.saveOutfit(
      const Outfit(
        'fav-look',
        'Weekend pink',
        [
          OutfitPiece('Top', 'cardigan-1'),
          OutfitPiece('Bottom', 'jeans'),
          OutfitPiece('Footwear', 'sneakers'),
        ],
        isFavorite: true,
        style: 'streetwear',
      ),
    );

    final encrypted = await encryptWardrobeBackup((
      await source.readBackup(),
      'vest-pass',
    ));
    final restored = await target.restoreBackup(
      await decryptWardrobeBackup((encrypted, 'vest-pass')),
    );
    final restoredItem = restored.items.firstWhere(
      (item) => item.id == 'cardigan-1',
    );
    expect(restoredItem.garmentType, 'Cardigan');
    expect(restoredItem.seasons, ['Autumn', 'Spring']);
    expect(restoredItem.pattern, 'Striped');
    expect(restoredItem.warmthLevel, 4);

    final restoredOutfit = restored.byId('fav-look')!;
    expect(restoredOutfit.isFavorite, isTrue);
    expect(restoredOutfit.style, 'streetwear');
  });
}
