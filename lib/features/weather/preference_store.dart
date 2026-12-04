import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sembast/sembast.dart';

import '../../data/wardrobe_providers.dart';

abstract interface class PreferenceStore {
  Stream<Map<String, dynamic>?> watch(String key);

  /// Re-reads watched keys so another device's preferences become visible.
  Future<void> refresh();
  Future<void> write(String key, Map<String, dynamic>? value);
}

class LocalPreferenceStore implements PreferenceStore {
  LocalPreferenceStore(this.database);
  final Database database;
  final _records = stringMapStoreFactory.store('preferences');

  @override
  Stream<Map<String, dynamic>?> watch(String key) => _records
      .record(key)
      .onSnapshot(database)
      .map((snapshot) => snapshot?.value);

  @override
  Future<void> refresh() async {}

  @override
  Future<void> write(String key, Map<String, dynamic>? value) async {
    final record = _records.record(key);
    if (value == null) {
      await record.delete(database);
    } else {
      await record.put(database, value);
    }
  }
}

final preferenceStoreProvider = FutureProvider<PreferenceStore>(
  (ref) async => LocalPreferenceStore(await ref.watch(databaseProvider.future)),
);
