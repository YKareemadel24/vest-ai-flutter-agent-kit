import 'package:ai_wardrobe_app/core/widgets.dart';
import 'package:ai_wardrobe_app/data/demo.dart';
import 'package:ai_wardrobe_app/data/wardrobe_providers.dart';
import 'package:ai_wardrobe_app/features/calendar/presentation/calendar_screen.dart';
import 'package:ai_wardrobe_app/features/outfits/presentation/outfit_details_screen.dart';
import 'package:ai_wardrobe_app/main.dart';
import 'package:ai_wardrobe_app/features/weather/style_preferences.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'test_app.dart';

Future<void> launch(WidgetTester tester, {DateTime? today}) async {
  await tester.binding.setSurfaceSize(const Size(394, 820));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(testApp(today: today));
  await tester.pumpAndSettle();
}

Future<void> tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('empty home date explains the missing outfit and forecast', (
    tester,
  ) async {
    await launch(tester);
    final date = DateTime(2026, 10, 30);
    await tapVisible(
      tester,
      find.byWidgetPredicate(
        (widget) => widget is DatePill && widget.date == date,
      ),
    );
    expect(find.text('No outfit planned'), findsOneWidget);
    expect(find.text('Forecast unavailable'), findsOneWidget);
    expect(find.text('View Outfit Details'), findsNothing);
    await tapVisible(tester, find.text('Suggest an outfit'));
    expect(find.text('Suggested outfit'), findsOneWidget);
    await tapVisible(tester, find.text('View Full Calendar'));
    final container = ProviderScope.containerOf(
      tester.element(find.byType(WardrobeApp)),
    );
    expect(container.read(calendarDateProvider), date);
  });

  test('an outfit with a missing garment is unavailable', () {
    const outfit = Outfit('incomplete', 'Incomplete', [
      OutfitPiece('Top', 'pink-tee'),
      OutfitPiece('Footwear', 'missing'),
    ]);
    expect(outfit.availablePieces([demoPhotoItem]), isEmpty);
  });

  testWidgets(
    'home previews owned pieces and opens the selected date in Calendar',
    (tester) async {
      await launch(tester);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(WardrobeApp)),
      );
      final repo = container.read(outfitRepositoryProvider);
      expect(find.textContaining('Demo weather'), findsOneWidget);
      expect(find.byType(GarmentImage), findsWidgets);
      await tapVisible(tester, find.text('View Outfit Details'));
      expect(find.text(repo.forDate(demoToday)!.name), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();

      final tomorrow = DateTime(
        demoToday.year,
        demoToday.month,
        demoToday.day + 1,
      );
      await tapVisible(
        tester,
        find.byWidgetPredicate(
          (widget) => widget is DatePill && widget.date == tomorrow,
        ),
      );
      expect(find.text("Today's Outfit"), findsNothing);
      await tapVisible(tester, find.text('View Outfit Details'));
      expect(find.text(repo.forDate(tomorrow)!.name), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();

      await tapVisible(tester, find.text('View Full Calendar'));
      expect(find.text('October 2026'), findsOneWidget);
      expect(container.read(calendarDateProvider), tomorrow);
      await tapVisible(tester, find.byTooltip('Next month'));
      await tapVisible(tester, find.byTooltip('Home'));
      await tapVisible(tester, find.text('View Full Calendar'));
      expect(find.text('October 2026'), findsOneWidget);
      expect(container.read(calendarDateProvider), tomorrow);
    },
  );

  testWidgets('outfit suggestion leaves the planned outfit untouched', (
    tester,
  ) async {
    await launch(tester);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(WardrobeApp)),
    );
    final repo = container.read(outfitRepositoryProvider);
    final planned = repo.forDate(demoToday)!;
    await tapVisible(tester, find.byTooltip('Suggest an outfit'));
    expect(find.text('Suggested outfit'), findsOneWidget);
    await tapVisible(tester, find.text('View Outfit Details'));
    expect(find.text('Why it matches'), findsOneWidget);
    expect(find.text(planned.name), findsNothing);
    final swap = find.byIcon(Icons.swap_horiz).first;
    final swappedName = tester
        .widget<IconButton>(
          find.ancestor(of: swap, matching: find.byType(IconButton)),
        )
        .tooltip!
        .substring(5);
    await tapVisible(tester, swap);
    expect(find.text('Clear pins and swaps'), findsOneWidget);
    await tapVisible(tester, find.text('View Outfit Details'));
    expect(find.text(swappedName), findsNothing);
    await tapVisible(tester, find.text('Save outfit'));
    expect(find.byTooltip('Edit outfit'), findsOneWidget);
    expect(
      container.read(outfitRepositoryProvider).forDate(demoToday)!.id,
      planned.id,
    );
  });

  testWidgets(
    'calendar aligns November and December and opens planned and empty dates',
    (tester) async {
      await launch(tester, today: DateTime(2026, 11, 1));
      final container = ProviderScope.containerOf(
        tester.element(find.byType(WardrobeApp)),
      );
      final repo = container.read(outfitRepositoryProvider);
      await tapVisible(tester, find.byTooltip('Calendar'));
      expect(find.text('November 2026'), findsOneWidget);
      final first = find.byKey(const ValueKey('calendar-2026-11-01'));
      final saturday = find.byKey(const ValueKey('calendar-2026-11-07'));
      final eighth = find.byKey(const ValueKey('calendar-2026-11-08'));
      expect(tester.getTopLeft(first).dy, tester.getTopLeft(saturday).dy);
      expect(tester.getTopLeft(first).dx, tester.getTopLeft(eighth).dx);
      expect(
        tester.getTopLeft(eighth).dy,
        greaterThan(tester.getTopLeft(first).dy),
      );
      await tapVisible(tester, first);
      expect(find.text(repo.forDate(DateTime(2026, 11))!.name), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();

      await tapVisible(tester, find.byTooltip('Next month'));
      expect(find.text('December 2026'), findsOneWidget);
      final decemberFirst = find.byKey(const ValueKey('calendar-2026-12-01'));
      expect(
        tester.getCenter(decemberFirst).dx,
        closeTo(tester.getCenter(find.text('Tue')).dx, 1),
      );
      await tapVisible(tester, decemberFirst);
      expect(find.text('No outfit planned.'), findsOneWidget);
      expect(find.text('Choose saved outfit'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tapVisible(tester, find.byTooltip('Previous month'));
      expect(find.text('November 2026'), findsOneWidget);
    },
  );

  testWidgets(
    'changing a planned date requires confirmation and removal keeps the outfit',
    (tester) async {
      await launch(tester);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(WardrobeApp)),
      );
      final dateCell = find.byKey(const ValueKey('calendar-2026-10-28'));
      await tapVisible(tester, find.byTooltip('Calendar'));
      await tapVisible(tester, dateCell);
      await tapVisible(tester, find.text('Change outfit'));
      await tapVisible(tester, find.text('Rose and denim'));
      expect(find.text('Replace scheduled outfit?'), findsOneWidget);
      await tapVisible(tester, find.text('Cancel'));
      expect(
        container.read(outfitRepositoryProvider).forDate(demoToday)?.id,
        'linen-days',
      );
      await tapVisible(tester, find.text('Change outfit'));
      await tapVisible(tester, find.text('Rose and denim'));
      await tapVisible(tester, find.text('Replace'));
      expect(
        container.read(outfitRepositoryProvider).forDate(demoToday)?.id,
        'rose-denim',
      );
      await tapVisible(tester, find.text('Remove from date'));
      await tapVisible(tester, find.text('Remove'));
      final repository = container.read(outfitRepositoryProvider);
      expect(repository.forDate(demoToday), isNull);
      expect(repository.byId('rose-denim'), isNotNull);
    },
  );

  test('month navigation clamps to valid dates, including leap years', () {
    final container = ProviderContainer(
      overrides: [wardrobeTodayProvider.overrideWithValue(demoToday)],
    );
    addTearDown(container.dispose);
    final calendar = container.read(calendarDateProvider.notifier);
    calendar.select(DateTime(2028, 1, 31));
    calendar.moveMonth(1);
    expect(container.read(calendarDateProvider), DateTime(2028, 2, 29));
    calendar.select(DateTime(2027, 12, 31));
    calendar.moveMonth(1);
    expect(container.read(calendarDateProvider), DateTime(2028, 1, 31));
  });
}
