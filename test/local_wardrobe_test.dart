import 'dart:io';
import 'dart:typed_data';

import 'package:ai_wardrobe_app/data/local_wardrobe.dart';
import 'package:ai_wardrobe_app/features/outfits/domain/outfit.dart';
import 'package:ai_wardrobe_app/features/wardrobe/domain/wardrobe.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sembast/sembast_io.dart';
import 'package:sembast/sembast_memory.dart';

void main() {
  final now = DateTime(2026, 11, 19);
  final garment = ClothingItem(
    'new-top',
    'Linen top',
    '',
    'Tops',
    '#998877',
    [],
    0,
    hasPhoto: true,
    purchasePrice: PurchasePrice.parse('95.50', 'EGP'),
  );
  const valid = Outfit('new-look', 'Work look', [
    OutfitPiece('Top', 'new-top'),
    OutfitPiece('Bottom', 'trousers'),
    OutfitPiece('Footwear', 'sneakers'),
  ]);

  test('garment, photo, edited metadata, outfit, local date and unique wear survive reopening', () async {
    final directory = await Directory.systemTemp.createTemp('wardrobe-test');
    addTearDown(() => directory.delete(recursive: true));
    final path = '${directory.path}/wardrobe.db';
    final initial = await databaseFactoryIo.openDatabase(path);
    final repository = LocalWardrobe(initial);
    await repository.initialize(now);
    final photo = Uint8List.fromList([1, 2, 3]);
    await repository.saveGarment(garment, photo: photo);
    await repository.saveGarment(
      garment.copyWith(name: 'Edited top'),
      edit: true,
    );
    await repository.saveOutfit(valid);
    final day = DateTime(2026, 12, 1, 23, 45);
    await repository.schedule(day, valid.id, expected: null);
    await Future.wait([
      repository.wear(garment.id, now),
      repository.wear(garment.id, DateTime(2026, 11, 19, 23)),
    ]);
    await initial.close();

    final reopened = await databaseFactoryIo.openDatabase(path);
    addTearDown(reopened.close);
    final next = LocalWardrobe(reopened);
    final snapshot = await next.initialize(now);
    expect(
      snapshot.items.singleWhere((item) => item.id == garment.id).name,
      'Edited top',
    );
    expect(await next.watchPhoto(garment.id).first, photo);
    expect(snapshot.forDate(DateTime(2026, 12, 1))?.id, valid.id);
    expect(snapshot.wornDates(garment.id), ['2026-11-19']);
    expect(
      snapshot.items
          .singleWhere((item) => item.id == garment.id)
          .purchasePrice
          ?.perWear(1),
      'EGP 95.50',
    );
    expect(
      snapshot.items.singleWhere((item) => item.id == garment.id).wearCount,
      1,
    );
    final updated = await next.deleteGarment(garment.id);
    expect(updated.byId(valid.id), isNull);
    expect(updated.forDate(day), isNull);
    expect(updated.wornDates(garment.id), isEmpty);
    expect(await next.watchPhoto(garment.id).first, isNull);
  });

  test('weather changes ranking and the planner creates and rotates owned combinations', () async {
    final database = await newDatabaseFactoryMemory().openDatabase('rotation');
    addTearDown(database.close);
    final repository = LocalWardrobe(database);
    final seeded = await repository.initialize(now);
    final start = DateTime(2027, 6, 1);
    const cool = (low: 5.0, high: 12.0, rain: null as int?);
    const hot = (low: 21.0, high: 32.0, rain: null as int?);
    expect(seeded.rankedOutfits(start, weather: cool).first.id, 'city-layers');
    expect(seeded.rankedOutfits(start, weather: hot).first.id, 'linen-days');
    await repository.schedule(start, 'rose-denim', expected: null);
    expect(await repository.fillOpenDays(start, {'2027-06-02': cool}), 9);
    final planned = await repository.watch().first;
    expect(planned.forDate(start)?.id, 'rose-denim');
    final coolLook = planned.forDate(DateTime(2027, 6, 2))!;
    expect(coolLook.pieces.map((p) => p.slot), contains('Outerwear'));
    expect(planned.forDate(DateTime(2027, 6, 3))!.id, isNot(coolLook.id));
    expect(await repository.fillOpenDays(start, {}), 0);
    // No saved outfits and only one eligible owned combination.
    for (final item in planned.items.where(
      (i) => !{'linen-shirt', 'chinos', 'boots'}.contains(i.id),
    )) {
      await repository.deleteGarment(item.id);
    }
    final next = DateTime(2027, 7, 28);
    expect(await repository.fillOpenDays(next, {}), 10);
    final single = await repository.watch().first;
    expect(single.forDate(DateTime(2027, 8, 6))!.id, single.forDate(next)!.id);
  });

  test('invalid outfits and stale calendar replacement are rejected', () async {
    final database = await newDatabaseFactoryMemory().openDatabase('wardrobe');
    addTearDown(database.close);
    final repository = LocalWardrobe(database);
    await repository.initialize(now);
    await expectLater(
      repository.saveOutfit(valid),
      throwsA(isA<WardrobeProblem>()),
    );
    await repository.saveGarment(garment, photo: Uint8List.fromList([1]));
    await expectLater(
      repository.saveOutfit(
        const Outfit('wrong', 'Wrong slots', [
          OutfitPiece('Top', 'trousers'),
          OutfitPiece('Bottom', 'trousers'),
          OutfitPiece('Footwear', 'sneakers'),
        ]),
      ),
      throwsA(isA<WardrobeProblem>()),
    );
    await repository.saveOutfit(valid);
    final day = DateTime(2026, 12, 2);
    await repository.schedule(day, valid.id, expected: null);
    await expectLater(
      repository.schedule(day, 'rose-denim', expected: null),
      throwsA(isA<WardrobeProblem>()),
    );
    final changed = await repository.schedule(
      day,
      'rose-denim',
      expected: valid.id,
    );
    expect(changed.forDate(day)?.id, 'rose-denim');
    expect(
      (await repository.schedule(
        day,
        null,
        expected: 'rose-denim',
      )).forDate(day),
      isNull,
    );
  });
}
