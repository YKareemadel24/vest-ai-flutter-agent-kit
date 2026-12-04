import '../../data/wardrobe_sync.dart';

String syncDescription(SyncStatus status, {DateTime? now}) {
  if (status.isSyncing) return 'Syncing…';
  if (status.failed) {
    return status.message ??
        'Sync failed. Check your connection and try again.';
  }
  final at = status.lastSyncedAt?.toLocal();
  if (at == null) return 'Not synced yet';
  final elapsed = (now ?? DateTime.now()).difference(at);
  if (elapsed.inMinutes < 1) return 'Synced just now';
  if (elapsed.inMinutes < 60) return 'Synced ${elapsed.inMinutes} min ago';
  if (elapsed.inHours < 24) return 'Synced ${elapsed.inHours} h ago';
  final month = at.month.toString().padLeft(2, '0');
  final day = at.day.toString().padLeft(2, '0');
  return 'Synced on ${at.year}-$month-$day';
}
