import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:sembast/sembast_memory.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../features/weather/style_preferences.dart';
import 'demo.dart';
import 'local_wardrobe.dart';
import 'wardrobe_sync.dart';

typedef CloudState = ({
  int revision,
  WardrobeSnapshot wardrobe,
  Map<String, String> media,
  Map<String, String> thumbnails,
});

abstract interface class WardrobeGateway {
  Future<CloudState> read();
  Future<int> commit(
    int revision,
    WardrobeSnapshot next,
    Map<String, String> media,
  );
  Future<String> upload(String id, Uint8List bytes);
  Future<Uint8List> download(String path);
  Future<void> remove(List<String> paths);
  Future<void> collectUnused();
}

class SupabaseWardrobeGateway implements WardrobeGateway {
  SupabaseWardrobeGateway(this.client, this.owner);
  final SupabaseClient client;
  final String owner;
  StorageFileApi get bucket => client.storage.from('wardrobe-media');

  @override
  Future<CloudState> read() async {
    final row = await client.rpc(
      'read_wardrobe',
      params: {'expected_owner': owner},
    );
    if (row == null) {
      throw const WardrobeProblem('Sign in again to open this wardrobe.');
    }
    return (
      revision: row['revision'] as int,
      wardrobe: WardrobeSnapshot.fromMap(
        Map<String, Object?>.from(row['wardrobe'] as Map),
      ),
      media: Map<String, String>.from(row['media'] as Map),
      thumbnails: Map<String, String>.from(row['thumbnails'] as Map? ?? {}),
    );
  }

  @override
  Future<int> commit(
    int revision,
    WardrobeSnapshot next,
    Map<String, String> media,
  ) async => await client.rpc(
    'save_wardrobe',
    params: {
      'expected_owner': owner,
      'expected_revision': revision,
      'wardrobe': next.toMap(),
      'media': media,
    },
  ) as int;

  @override
  Future<String> upload(String id, Uint8List bytes) async {
    final path = '$owner/$id/${const Uuid().v4()}.png';
    await bucket.uploadBinary(
      path,
      bytes,
      fileOptions: const FileOptions(contentType: 'image/png'),
    );
    return path;
  }

  @override
  Future<Uint8List> download(String path) async {
    if (!path.startsWith('$owner/')) {
      throw const WardrobeProblem('Photo unavailable.');
    }
    final url = await bucket.createSignedUrl(path, 60);
    final response = await http
        .get(Uri.parse(url))
        .timeout(const Duration(seconds: 20));
    if (response.statusCode != 200) {
      throw const WardrobeProblem('Could not load the photo. Try again.');
    }
    return response.bodyBytes;
  }

  @override
  Future<void> remove(List<String> paths) async {
    if (paths.isNotEmpty) await bucket.remove(paths);
  }

  @override
  Future<void> collectUnused() async {
    final paths = await client.rpc('unused_wardrobe_media');
    await remove(List<String>.from(paths as List));
  }
}

class CloudWardrobe implements WardrobeStorage {
  CloudWardrobe(this.gateway);
  final WardrobeGateway gateway;
  late CloudState _current;
  bool _closed = false;
  SyncStatus _sync = const SyncStatus.idle(null);
  Future<void> _tail = Future.value();
  final _updates = StreamController<CloudState>.broadcast(sync: true);
  final _syncUpdates = StreamController<SyncStatus>.broadcast(sync: true);
  void dispose() {
    _closed = true;
    unawaited(_updates.close());
    unawaited(_syncUpdates.close());
  }

  void _publish(CloudState state) {
    if (_closed) return;
    _current = state;
    _updates.add(state);
  }

  void _setSync(SyncStatus status) {
    if (_closed) return;
    _sync = status;
    _syncUpdates.add(status);
  }

  // Serialize reads and writes so a refresh cannot publish an older revision
  // after a committed change.
  Future<T> _serial<T>(Future<T> Function() action) {
    final result = _tail.then((_) => action());
    _tail = result.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return result;
  }

  @override
  Future<WardrobeSnapshot> initialize(DateTime today) async {
    final result = await gateway.read();
    _publish(result);
    _setSync(SyncStatus.idle(DateTime.now()));
    unawaited(gateway.collectUnused().catchError((Object _) {}));
    return result.wardrobe;
  }

  @override
  Future<void> refresh() => _serial(() async {
    if (_closed) return;
    _setSync(SyncStatus.syncing(_sync.lastSyncedAt));
    try {
      final latest = await gateway.read();
      if (_closed) return;
      _publish(latest);
      _setSync(SyncStatus.idle(DateTime.now()));
    } on WardrobeProblem {
      _setSync(
        SyncStatus.failed(_sync.lastSyncedAt, 'Sign in again to refresh.'),
      );
      rethrow;
    } catch (_) {
      const problem = WardrobeProblem(
        'Could not refresh the wardrobe. Check your connection and try again.',
      );
      _setSync(SyncStatus.failed(_sync.lastSyncedAt, problem.message));
      throw problem;
    }
  });

  @override
  Stream<SyncStatus> get syncStatus => Stream.multi((events) {
    events.add(_sync);
    final sub = _syncUpdates.stream.listen(
      events.add,
      onError: events.addError,
      onDone: events.close,
    );
    events.onCancel = sub.cancel;
  });

  Stream<CloudState> _states() => Stream.multi((events) {
    events.add(_current);
    final sub = _updates.stream.listen(
      events.add,
      onError: events.addError,
      onDone: events.close,
    );
    events.onCancel = sub.cancel;
  });
  @override
  Stream<WardrobeSnapshot> watch() => _states().map((s) => s.wardrobe);
  @override
  Stream<Uint8List?> watchPhoto(String id, {bool thumbnail = false}) =>
      _states()
          .map((s) => thumbnail ? s.thumbnails[id] ?? s.media[id] : s.media[id])
          .distinct()
          .asyncMap(
            (path) async => path == null ? null : await gateway.download(path),
          );

  // Run the same validation and mutation as offline mode on an isolated copy.
  // Publish only after the server commits the entire operation at its revision.
  Future<T> _change<T>(
    Future<T> Function(LocalWardrobe) action, {
    Map<String, Uint8List> uploads = const {},
    Map<String, ({String cutout, String thumbnail})> reviewed = const {},
    bool replacePhotos = false,
  }) => _serial(() async {
    final base = _current;
    final db = await newDatabaseFactoryMemory().openDatabase('staging');
    try {
      await LocalWardrobe.stage(db, base.wardrobe.toMap());
      final staging = LocalWardrobe(db);
      final result = await action(staging);
      final next = await staging.watch().first;
      final media = <String, String>{if (!replacePhotos) ...base.media};
      final needed = next.items
          .where((i) => i.hasPhoto)
          .map((i) => i.id)
          .toSet();
      media.removeWhere((id, _) => !needed.contains(id));
      for (final entry in uploads.entries) {
        media[entry.key] = await gateway.upload(entry.key, entry.value);
      }
      for (final entry in reviewed.entries) {
        media[entry.key] = entry.value.cutout;
      }
      final thumbnails = {
        for (final entry in base.thumbnails.entries)
          if (media[entry.key] != null &&
              media[entry.key] == base.media[entry.key])
            entry.key: entry.value,
        for (final entry in reviewed.entries) entry.key: entry.value.thumbnail,
      };
      final revision = await gateway.commit(base.revision, next, media);
      if (!_closed && revision > _current.revision) {
        _publish((
          revision: revision,
          wardrobe: next,
          media: media,
          thumbnails: thumbnails,
        ));
      }
      _setSync(SyncStatus.idle(DateTime.now()));
      final obsolete = {
        ...base.media.values,
        ...base.thumbnails.values,
      }.difference({...media.values, ...thumbnails.values}).toList();
      unawaited(gateway.remove(obsolete).catchError((Object _) {}));
      return result;
    } on WardrobeProblem {
      rethrow;
    } catch (_) {
      // A timeout can occur after commit. Refresh before retrying, and leave
      // unreferenced uploads to the server's age-gated cleanup query.
      try {
        final latest = await gateway.read();
        if (!_closed && latest.revision >= _current.revision) _publish(latest);
        _setSync(SyncStatus.idle(DateTime.now()));
      } catch (_) {}
      throw const WardrobeProblem(
        'Could not confirm the change. Review the wardrobe and try again.',
      );
    } finally {
      await db.close();
    }
  });

  @override
  Future<WardrobeSnapshot> saveGarment(
    ClothingItem item, {
    bool edit = false,
    Uint8List? photo,
    ({String cutout, String thumbnail})? reviewedMedia,
  }) => _change(
    (s) => s.saveGarment(item, edit: edit, photo: photo),
    uploads: {if (reviewedMedia == null) item.id: ?photo},
    reviewed: {item.id: ?reviewedMedia},
  );
  @override
  Future<WardrobeSnapshot> deleteGarment(String id) =>
      _change((s) => s.deleteGarment(id));
  @override
  Future<WardrobeSnapshot> saveOutfit(Outfit outfit, {bool edit = false}) =>
      _change((s) => s.saveOutfit(outfit, edit: edit));
  @override
  Future<WardrobeSnapshot> toggleFavoriteOutfit(String id) =>
      _change((s) => s.toggleFavoriteOutfit(id));
  @override
  Future<WardrobeSnapshot> deleteOutfit(String id) =>
      _change((s) => s.deleteOutfit(id));
  @override
  Future<WardrobeSnapshot> wear(String id, DateTime day) =>
      _change((s) => s.wear(id, day));
  @override
  Future<WardrobeSnapshot> wearOutfit(
    String outfitId,
    DateTime day, {
    bool scheduleForDay = true,
  }) => _change(
    (s) => s.wearOutfit(outfitId, day, scheduleForDay: scheduleForDay),
  );
  @override
  Future<WardrobeSnapshot> schedule(
    DateTime day,
    String? outfitId, {
    required String? expected,
  }) => _change((s) => s.schedule(day, outfitId, expected: expected));
  @override
  Future<int> fillOpenDays(
    DateTime start,
    Map<String, OutfitWeather> forecast, {
    StylePreferences preferences = const StylePreferences(),
  }) =>
      _change((s) => s.fillOpenDays(start, forecast, preferences: preferences));

  @override
  Future<Map<String, Object?>> readBackup() async {
    final base = _current;
    final photos = <String, String>{};
    var size = 0;
    for (final entry in base.media.entries) {
      final bytes = await gateway.download(entry.value);
      size += bytes.length;
      if (size > 24 * 1024 * 1024) {
        throw const WardrobeProblem('The wardrobe is too large to back up.');
      }
      photos[entry.key] = base64Encode(bytes);
    }
    return {'wardrobe': base.wardrobe.toMap(), 'photos': photos};
  }

  @override
  Future<WardrobeSnapshot> restoreBackup(Map<String, Object?> backup) {
    final uploads = <String, Uint8List>{};
    return _change(
      (s) async {
        final next = await s.restoreBackup(backup);
        for (final entry in Map<String, String>.from(
          backup['photos'] as Map,
        ).entries) {
          uploads[entry.key] = base64Decode(entry.value);
        }
        return next;
      },
      uploads: uploads,
      replacePhotos: true,
    );
  }
}
