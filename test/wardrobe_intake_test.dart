import 'dart:io';
import 'dart:typed_data';

import 'package:ai_wardrobe_app/data/demo.dart';
import 'package:ai_wardrobe_app/features/intake/presentation/review_screen.dart';
import 'package:ai_wardrobe_app/features/intake/data/clothing_photos.dart';
import 'package:ai_wardrobe_app/features/wardrobe/presentation/clothing_details_screen.dart';
import 'package:ai_wardrobe_app/features/wardrobe/presentation/wardrobe_screen.dart';
import 'package:ai_wardrobe_app/data/wardrobe_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ai_wardrobe_app/main.dart';

import 'test_app.dart';

void main() {
  Future<void> openTab(WidgetTester tester, String label) async {
    await tester.pumpWidget(testApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text(label).last);
    await tester.pumpAndSettle();
  }

  testWidgets('wardrobe combines case-insensitive search and category', (
    tester,
  ) async {
    await openTab(tester, 'Wardrobe');
    await tester.enterText(find.byType(TextField), '  TAILORED  ');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tailored trousers'));
    await tester.pumpAndSettle();
    expect(find.text('Clothing Details'), findsOneWidget);
    expect(find.text('Bottoms'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('  TAILORED  '), findsOneWidget);
    await tester.tap(find.byTooltip('Filter by category'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Footwear'));
    await tester.pumpAndSettle();
    expect(find.text('No matching items'), findsOneWidget);
    await tester.tap(find.text('Reset filters'));
    await tester.pumpAndSettle();
    expect(find.text('Tailored trousers'), findsOneWidget);
  });

  testWidgets('wardrobe searches descriptions and tags', (tester) async {
    final container = ProviderContainer(
      overrides: [
        wardrobeProvider.overrideWithValue(const DemoWardrobe().items),
      ],
    );
    addTearDown(container.dispose);
    final sample = container.read(wardrobeProvider).first;
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: WardrobeScreen()),
      ),
    );
    for (final query in [sample.description, sample.tags.first]) {
      await tester.enterText(find.byType(TextField), query.toUpperCase());
      await tester.pumpAndSettle();
      expect(find.text(sample.name), findsOneWidget);
    }
  });

  testWidgets('empty wardrobe offers first-item intake', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [wardrobeProvider.overrideWithValue(const [])],
        child: const MaterialApp(home: WardrobeScreen()),
      ),
    );
    expect(find.text('Add your first item'), findsOneWidget);
    expect(find.text('No matching items'), findsNothing);
  });

  testWidgets(
    'missing clothing and missing intake source have recovery actions',
    (tester) async {
      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(home: ClothingDetailsScreen(id: 'missing')),
        ),
      );
      expect(find.text('View wardrobe'), findsOneWidget);
      await tester.pumpWidget(const MaterialApp(home: ReviewScreen()));
      expect(find.text('Choose photo'), findsOneWidget);
    },
  );

  testWidgets('gallery CRUD, wear history and confirmed dependent cleanup', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(430, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(testApp(photos: _Picker()));
    await tester.pumpAndSettle();
    Future<void> tap(Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    await tap(find.text('Add'));
    await tap(find.text('Take Photo'));
    expect(find.text('Add Clothing Item'), findsOneWidget);
    await tap(find.text('Choose from Photos'));
    expect(find.text('Review Clothing'), findsOneWidget);
    await tap(find.text('Save item'));
    expect(find.text('Enter an item name.'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField).first, 'Work shirt');
    await tap(find.text('Save item'));
    await tap(find.text('Work shirt'));
    await tap(find.text('Edit item'));
    await tester.enterText(
      find.byType(TextFormField).first,
      'Linen work shirt',
    );
    await tap(find.text('Save item'));
    expect(find.text('Linen work shirt'), findsOneWidget);
    await tap(find.text('Mark worn today'));
    expect(find.text('Worn today'), findsOneWidget);
    expect(find.text('Wednesday, October 28, 2026'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tap(find.text('Calendar'));
    await tap(find.byKey(const ValueKey('calendar-2026-10-30')));
    await tap(find.text('Build new outfit'));
    await tester.enterText(find.byType(TextFormField), 'Friday look');
    await tap(find.text('Save outfit'));
    expect(find.text('Select a garment for this slot.'), findsNWidgets(3));
    for (final (slot, garment) in [
      ('Top', 'Linen work shirt'),
      ('Bottom', 'Tailored trousers'),
      ('Footwear', 'Canvas sneakers'),
    ]) {
      await tap(find.text(slot));
      await tap(find.text(garment).last);
    }
    await tap(find.text('Save outfit'));
    expect(find.text('Friday look'), findsOneWidget);
    final ref = ProviderScope.containerOf(
      tester.element(find.byType(WardrobeApp)),
    );
    expect(
      ref.read(outfitRepositoryProvider).forDate(DateTime(2026, 10, 30))?.name,
      'Friday look',
    );
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Wardrobe'),
      ),
    );
    await tap(find.text('Linen work shirt'));
    await tester.scrollUntilVisible(find.text('Delete item'), 180);
    await tap(find.text('Delete item'));
    await tap(find.text('Cancel'));
    expect(find.text('Linen work shirt'), findsOneWidget);
    await tap(find.text('Delete item'));
    await tap(find.text('Delete'));
    expect(find.text('Linen work shirt'), findsNothing);
    expect(
      ref.read(outfitRepositoryProvider).forDate(DateTime(2026, 10, 30)),
      isNull,
    );
  });
}

class _Picker extends ClothingPhotos {
  @override
  Future<Uint8List?> pick({required bool camera}) async =>
      camera ? null : File('assets/demo/pink-tee.png').readAsBytesSync();
}
