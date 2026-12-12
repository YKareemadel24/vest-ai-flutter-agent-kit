import 'package:ai_wardrobe_app/app/app_shell.dart';
import 'package:ai_wardrobe_app/core/widgets.dart';
import 'package:ai_wardrobe_app/data/demo.dart';

import 'test_app.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'all twelve garments have local assets and every outfit uses owned pieces',
    () async {
      final items = const DemoWardrobe().items;
      final ids = items.map((item) => item.id).toSet();
      expect(ids.length, 12);
      for (final item in items) {
        final data = await rootBundle.load(item.imagePath);
        expect(data.lengthInBytes, greaterThan(0));
      }
      for (final outfit in const DemoOutfits().outfits) {
        expect(
          outfit.pieces.map((piece) => piece.itemId),
          everyElement(isIn(ids)),
        );
      }
    },
  );

  testWidgets('switching tabs keeps both the search and the browsed month', (
    tester,
  ) async {
    await tester.pumpWidget(testApp(today: DateTime(2026, 11, 1)));
    await tester.pumpAndSettle();
    Future<void> selectTab(String label) async {
      await tester.tap(
        find.descendant(
          of: find.byType(VestBottomBar),
          matching: find.byTooltip(label),
        ),
      );
      await tester.pumpAndSettle();
    }

    await selectTab('Wardrobe');
    await tester.enterText(find.byType(TextField), 'linen');
    await selectTab('Calendar');
    await tester.tap(find.byTooltip('Next month'));
    await tester.pumpAndSettle();
    await selectTab('Wardrobe');
    expect(find.text('linen'), findsOneWidget);
    expect(find.text('Linen shirt'), findsOneWidget);
    await selectTab('Calendar');
    expect(find.text('December 2026'), findsOneWidget);
  });

  for (final (width, height, scale) in [
    (320.0, 568.0, 1.6),
    (394.0, 852.0, 1.0),
  ]) {
    testWidgets(
      'four destinations keep labeled controls at width $width and text scale $scale',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width, height);
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await tester.pumpWidget(testApp(today: DateTime(2026, 11, 1)));
        await tester.pumpAndSettle();
        expect(find.text("Today's Outfit"), findsOneWidget);
        await tester.drag(find.byType(ListView), const Offset(0, -450));
        await tester.pumpAndSettle();
        expect(
          tester.getSemantics(find.byType(DatePill).first).label,
          contains('outfit planned'),
        );
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        await tester.tap(find.byTooltip('Settings'));
        await tester.pumpAndSettle();
        expect(find.text('Local wardrobe'), findsOneWidget);
        await tester.pageBack();
        await tester.pumpAndSettle();
        for (final tab in ['Calendar', 'Wardrobe', 'Add']) {
          await tester.tap(
            find.descendant(
              of: find.byType(VestBottomBar),
              matching: find.byTooltip(tab),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        }
        expect(find.byType(VestBottomBar), findsNothing);
        await tester.pageBack();
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<VestBottomBar>(find.byType(VestBottomBar))
              .selectedIndex,
          2,
        );
      },
    );
  }
}
