import 'package:flutter/foundation.dart';

/// Account wardrobes save to the server before a change returns, so the UI
/// only needs to distinguish idle, refreshing, and a failed refresh.
enum SyncPhase { idle, syncing, failed }

@immutable
class SyncStatus {
  const SyncStatus.idle(this.lastSyncedAt)
    : phase = SyncPhase.idle,
      message = null;

  const SyncStatus.syncing(this.lastSyncedAt)
    : phase = SyncPhase.syncing,
      message = null;

  const SyncStatus.failed(this.lastSyncedAt, this.message)
    : phase = SyncPhase.failed;

  /// The offline wardrobe never syncs. Its null timestamp lets the UI show
  /// local-only state without claiming a server connection.
  const SyncStatus.local()
    : phase = SyncPhase.idle,
      lastSyncedAt = null,
      message = null;

  final SyncPhase phase;
  final DateTime? lastSyncedAt;
  final String? message;

  bool get isSyncing => phase == SyncPhase.syncing;
  bool get failed => phase == SyncPhase.failed;
}
