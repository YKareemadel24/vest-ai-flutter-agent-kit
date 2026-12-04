import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/wardrobe_providers.dart';
import '../weather/preference_store.dart';

/// Refreshes everything account mode can change on another device. The
/// wardrobe is authoritative for the sync indicator; preferences are loaded
/// best-effort so a preference failure cannot mask a completed wardrobe sync.
final accountSyncProvider = Provider<Future<void> Function()>((ref) {
  return () async {
    final repository = await ref.read(localRepositoryProvider.future);
    await repository.refresh();
    try {
      final preferences = await ref.read(preferenceStoreProvider.future);
      await preferences.refresh();
    } catch (_) {}
  };
});
