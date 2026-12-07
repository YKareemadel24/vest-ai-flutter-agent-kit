import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sembast/sembast_io.dart';
import 'package:sembast_web/sembast_web.dart';

import 'demo.dart';
import 'local_wardrobe.dart';
import 'wardrobe_sync.dart';

final clockProvider = Provider<DateTime Function()>((_) => DateTime.now);
final todayProvider = Provider<DateTime>((ref) {
  final now = ref.watch(clockProvider)();
  return DateTime(now.year, now.month, now.day);
});

final databaseProvider = FutureProvider<Database>(
  (ref) => openWardrobeDatabase(ref, 'ai_wardrobe'),
);

Future<Database> openWardrobeDatabase(Ref ref, String name) async {
  final database = kIsWeb
      ? await databaseFactoryWeb.openDatabase(name)
      : await databaseFactoryIo.openDatabase(
          '${(await getApplicationSupportDirectory()).path}/$name.db',
        );
  if (!ref.mounted) {
    await database.close();
    throw StateError('Database provider was disposed.');
  }
  ref.onDispose(database.close);
  return database;
}

final localRepositoryProvider = FutureProvider<WardrobeStorage>((ref) async {
  final today = ref.watch(todayProvider);
  final repository = LocalWardrobe(await ref.watch(databaseProvider.future));
  await repository.initialize(today);
  return repository;
});
final wardrobeSnapshotProvider = StreamProvider<WardrobeSnapshot>((ref) async* {
  final repository = await ref.watch(localRepositoryProvider.future);
  yield* repository.watch();
});
final syncStatusProvider = StreamProvider<SyncStatus>((ref) async* {
  final repository = await ref.watch(localRepositoryProvider.future);
  yield* repository.syncStatus;
});
final wardrobeProvider = Provider<List<ClothingItem>>(
  (ref) => ref.watch(wardrobeSnapshotProvider).value?.items ?? const [],
);
final outfitRepositoryProvider = Provider<OutfitRepository>(
  (ref) => ref.watch(wardrobeSnapshotProvider).requireValue,
);
final garmentPhotoProvider = StreamProvider.autoDispose
    .family<Uint8List?, String>((ref, id) async* {
      final repository = await ref.watch(localRepositoryProvider.future);
      yield* repository.watchPhoto(id);
    });
final garmentThumbnailProvider = StreamProvider.autoDispose
    .family<Uint8List?, String>((ref, id) async* {
      final repository = await ref.watch(localRepositoryProvider.future);
      yield* repository.watchPhoto(id, thumbnail: true);
    });
