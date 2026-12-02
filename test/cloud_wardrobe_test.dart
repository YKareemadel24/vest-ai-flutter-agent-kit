import 'dart:typed_data';

import 'package:ai_wardrobe_app/data/cloud_wardrobe.dart';
import 'package:ai_wardrobe_app/data/demo.dart';
import 'package:ai_wardrobe_app/data/local_wardrobe.dart';
import 'package:flutter_test/flutter_test.dart';

class MemoryGateway implements WardrobeGateway {
  CloudState state = (
    revision: 0,
    wardrobe: WardrobeSnapshot([], [], {}, {}),
    media: {},
  );
  final photos = <String, Uint8List>{};
  int serial = 0;
  @override
  Future<CloudState> read() async => state;
  @override
  Future<int> commit(
    int revision,
    WardrobeSnapshot next,
    Map<String, String> media,
  ) async {
    if (revision != state.revision) throw StateError('revision changed');
    state = (revision: revision + 1, wardrobe: next, media: Map.of(media));
    return state.revision;
  }

  @override
  Future<String> upload(String id, Uint8List bytes) async {
    final path = '$id/${++serial}';
    photos[path] = bytes;
    return path;
  }

  @override
  Future<Uint8List> download(String path) async => photos[path]!;
  @override
  Future<void> remove(List<String> paths) async {
    for (final path in paths) {
      photos.remove(path);
    }
  }

  @override
  Future<void> collectUnused() async {}
}

void main() {
  test(
    'independent sessions recover persisted records and reject a stale edit',
    () async {
      final gateway = MemoryGateway();
      final first = CloudWardrobe(gateway), second = CloudWardrobe(gateway);
      addTearDown(first.dispose);
      addTearDown(second.dispose);
      final date = DateTime(2026, 11, 27);
      await first.initialize(date);
      await second.initialize(date);
      final shirt = const DemoWardrobe().items.first;
      await first.saveGarment(shirt);
      await expectLater(
        second.saveGarment(shirt),
        throwsA(isA<WardrobeProblem>()),
      );
      expect((await second.watch().first).items.single.id, shirt.id);
      await second.wear(shirt.id, date);
      expect((await first.initialize(date)).wornDates(shirt.id), [
        '2026-11-27',
      ]);
    },
  );

  test('private photos survive backup restore and referenced media is cleaned on delete', () async {
    final gateway = MemoryGateway();
    final repo = CloudWardrobe(gateway);
    addTearDown(repo.dispose);
    await repo.initialize(DateTime(2026, 11, 27));
    const item = ClothingItem(
      'garment',
      'Shirt',
      '',
      'Tops',
      '#FFFFFF',
      [],
      0,
      hasPhoto: true,
    );
    final bytes = Uint8List.fromList([1, 2, 3]);
    await repo.saveGarment(item, photo: bytes);
    expect(await repo.watchPhoto(item.id).first, bytes);
    final backup = await repo.readBackup();
    await repo.restoreBackup(backup);
    expect(gateway.photos, hasLength(1));
    await repo.deleteGarment(item.id);
    expect(gateway.photos, isEmpty);
    expect(await repo.watchPhoto(item.id).first, isNull);
  });
}
