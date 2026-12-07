import 'dart:typed_data';

import 'package:ai_wardrobe_app/data/cloud_wardrobe.dart';
import 'package:ai_wardrobe_app/data/demo.dart';
import 'package:ai_wardrobe_app/data/local_wardrobe.dart';
import 'package:ai_wardrobe_app/data/wardrobe_sync.dart';
import 'package:flutter_test/flutter_test.dart';

class MemoryGateway implements WardrobeGateway {
  CloudState state = (
    revision: 0,
    wardrobe: WardrobeSnapshot([], [], {}, {}),
    media: {},
    thumbnails: {},
  );
  final photos = <String, Uint8List>{};
  int serial = 0;
  bool failReads = false;
  @override
  Future<CloudState> read() async {
    if (failReads) throw StateError('offline');
    return state;
  }

  @override
  Future<int> commit(
    int revision,
    WardrobeSnapshot next,
    Map<String, String> media,
  ) async {
    if (revision != state.revision) throw StateError('revision changed');
    state = (
      revision: revision + 1,
      wardrobe: next,
      media: Map.of(media),
      thumbnails: {},
    );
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
    'review commits the existing cutout and grid thumbnail without reuploading',
    () async {
      final gateway = MemoryGateway();
      final repo = CloudWardrobe(gateway);
      addTearDown(repo.dispose);
      await repo.initialize(DateTime(2026, 12, 7));
      const item = ClothingItem(
        'new',
        'Reviewed dress',
        '',
        'Dresses',
        '#ABCDEF',
        [],
        0,
        hasPhoto: true,
      );
      final cutout = Uint8List.fromList([10]), thumb = Uint8List.fromList([20]);
      gateway.photos.addAll({'cutout': cutout, 'thumb': thumb});
      await repo.saveGarment(
        item,
        photo: cutout,
        reviewedMedia: (cutout: 'cutout', thumbnail: 'thumb'),
      );
      expect(gateway.serial, 0);
      expect(await repo.watchPhoto('new').first, cutout);
      expect(await repo.watchPhoto('new', thumbnail: true).first, thumb);
      await repo.deleteGarment('new');
      expect(gateway.photos, isEmpty);
    },
  );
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

  test(
    'refresh loads another device revision and reports sync state',
    () async {
      final gateway = MemoryGateway();
      final repo = CloudWardrobe(gateway);
      addTearDown(repo.dispose);
      final date = DateTime(2026, 11, 27);
      await repo.initialize(date);
      final statuses = <SyncStatus>[];
      final subscription = repo.syncStatus.listen(statuses.add);
      addTearDown(subscription.cancel);
      final shirt = const DemoWardrobe().items.first;

      gateway.state = (
        revision: 1,
        wardrobe: WardrobeSnapshot([shirt], [], {}, {}),
        media: {},
        thumbnails: {},
      );
      await repo.refresh();
      await Future<void>.delayed(Duration.zero);

      expect((await repo.watch().first).items.single.id, shirt.id);
      expect(statuses.first, isA<SyncStatus>());
      expect(statuses.any((status) => status.isSyncing), isTrue);
      expect(statuses.last.phase, SyncPhase.idle);
      expect(statuses.last.lastSyncedAt, isNotNull);
    },
  );

  test('a failed refresh keeps the wardrobe and reports the problem', () async {
    final gateway = MemoryGateway();
    final repo = CloudWardrobe(gateway);
    addTearDown(repo.dispose);
    await repo.initialize(DateTime(2026, 11, 27));
    gateway.failReads = true;

    await expectLater(repo.refresh(), throwsA(isA<WardrobeProblem>()));
    expect((await repo.watch().first).items, isEmpty);
    final status = await repo.syncStatus.first;
    expect(status.phase, SyncPhase.failed);
    expect(status.message, contains('Could not refresh'));
  });
}
