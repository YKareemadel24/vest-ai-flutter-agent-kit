import 'dart:convert';
import 'dart:typed_data';

import 'package:ai_wardrobe_app/data/local_wardrobe.dart';
import 'package:ai_wardrobe_app/features/backup/data/wardrobe_backup.dart';
import 'package:ai_wardrobe_app/features/wardrobe/domain/wardrobe.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sembast/sembast_memory.dart';

void main() {
  const password = 'cardigan-and-sneakers';
  final day = DateTime(2026, 11, 24);

  test('an encrypted file restores photos, plans, and wear history', () async {
    final factory = newDatabaseFactoryMemory();
    final source = await factory.openDatabase('source');
    final target = await factory.openDatabase('target');
    addTearDown(source.close);
    addTearDown(target.close);
    final sourceWardrobe = LocalWardrobe(source);
    final targetWardrobe = LocalWardrobe(target);
    await sourceWardrobe.initialize(day);
    await targetWardrobe.initialize(day);
    const garment = ClothingItem(
      'secret-top',
      'Private shirt',
      '',
      'Tops',
      '#112233',
      [],
      0,
      hasPhoto: true,
    );
    final photo = Uint8List.fromList([1, 2, 3]);
    await sourceWardrobe.saveGarment(garment, photo: photo);
    await sourceWardrobe.wear(garment.id, day);
    await targetWardrobe.saveGarment(
      const ClothingItem(
        'old-photo',
        'Old shirt',
        '',
        'Tops',
        '#112233',
        [],
        0,
        hasPhoto: true,
      ),
      photo: photo,
    );
    await targetWardrobe.schedule(day, null, expected: 'linen-days');

    final payload = await sourceWardrobe.readBackup();
    final file = await encryptWardrobeBackup((payload, password));
    final otherFile = await encryptWardrobeBackup((payload, password));
    expect(
      utf8.decode(file, allowMalformed: true),
      isNot(contains(garment.name)),
    );
    expect(file, isNot(orderedEquals(otherFile)));
    final data = await decryptWardrobeBackup((file, password));
    final restored = await targetWardrobe.restoreBackup(data);
    expect(restored.items.map((item) => item.id), contains(garment.id));
    expect(restored.items.map((item) => item.id), isNot(contains('old-photo')));
    expect(restored.wornDates(garment.id), ['2026-11-24']);
    expect(restored.forDate(day)?.id, 'linen-days');
    expect(await targetWardrobe.watchPhoto(garment.id).first, photo);
    expect(await targetWardrobe.watchPhoto('old-photo').first, isNull);
  });

  test(
    'wrong password, tampered bytes, and broken data cannot be restored',
    () async {
      final db = await newDatabaseFactoryMemory().openDatabase('wardrobe');
      addTearDown(db.close);
      final repository = LocalWardrobe(db);
      await repository.initialize(day);
      final payload = await repository.readBackup();
      payload['wardrobe'] = {
        ...payload['wardrobe']! as Map<String, Object?>,
        'plans': {'2026-11-24': 'missing'},
      };
      final file = await encryptWardrobeBackup((payload, password));
      await expectLater(
        decryptWardrobeBackup((file, 'invalid password')),
        throwsFormatException,
      );
      final tampered = Uint8List.fromList(file)..[file.length - 1] ^= 0x01;
      await expectLater(
        decryptWardrobeBackup((tampered, password)),
        throwsFormatException,
      );
      await expectLater(
        repository.restoreBackup(await decryptWardrobeBackup((file, password))),
        throwsA(isA<WardrobeProblem>()),
      );
      expect((await repository.watch().first).forDate(day)?.id, 'linen-days');
    },
  );
}
