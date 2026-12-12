import 'package:ai_wardrobe_app/app/app_shell.dart';
import 'package:ai_wardrobe_app/data/wardrobe_providers.dart';
import 'package:ai_wardrobe_app/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sembast/sembast_memory.dart';

void main() {
  for (final skip in [true, false]) {
    testWidgets(
      'first visit remembers ${skip ? "Skip" : "Continue"} on restart',
      (tester) async {
        final db = await newDatabaseFactoryMemory().openDatabase('welcome');
        addTearDown(db.close);
        Future<void> launch() async {
          await tester.pumpWidget(
            ProviderScope(
              key: UniqueKey(),
              overrides: [databaseProvider.overrideWith((_) async => db)],
              child: const WardrobeApp(),
            ),
          );
          await tester.pumpAndSettle();
        }

        Future<void> tap(String label) async {
          final button = find.text(label);
          await tester.ensureVisible(button);
          await tester.tap(button);
          await tester.pumpAndSettle();
        }

        await launch();
        expect(find.text('Start your wardrobe'), findsOneWidget);
        if (skip) {
          await tap('Skip');
        } else {
          await tap('Continue');
          expect(find.text('Build an outfit'), findsOneWidget);
          await tap('Continue');
          expect(find.text('Plan what to wear'), findsOneWidget);
          await tap('Continue');
        }
        expect(find.byType(VestBottomBar), findsOneWidget);
        await launch();
        expect(find.byType(VestBottomBar), findsOneWidget);
        expect(find.text('Welcome to Vest AI'), findsNothing);
      },
    );
  }
}
