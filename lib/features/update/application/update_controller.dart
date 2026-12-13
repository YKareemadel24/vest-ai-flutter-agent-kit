import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/wardrobe_providers.dart';
import '../../weather/preference_store.dart';
import '../data/update_service.dart';

export '../data/update_service.dart';

/// The update dialog that should be on screen. Null means none.
class UpdatePromptState {
  const UpdatePromptState(
    this.offer, {
    this.progress,
    this.error,
    this.busy = false,
  });

  final UpdateOffer offer;

  /// 0 to 1 while downloading and the size is known.
  final double? progress;
  final String? error;

  /// A store screen is open, so the dialog's buttons wait.
  final bool busy;
}

class UpdateSnapshot {
  const UpdateSnapshot({this.report, this.checking = false, this.prompt});

  /// The last finished check. Null until one finishes.
  final UpdateReport? report;
  final bool checking;
  final UpdatePromptState? prompt;
}

final updateControllerProvider =
    NotifierProvider<UpdateController, UpdateSnapshot>(UpdateController.new);

class UpdateController extends Notifier<UpdateSnapshot> {
  static const _postponedKey = 'updatePrompt';

  /// A store that has not answered by then counts as unreachable.
  static const _checkTimeout = Duration(seconds: 20);
  StreamSubscription<InstallState>? _progress;
  Completer<UpdateReport>? _pending;
  Timer? _deadline;

  @override
  UpdateSnapshot build() {
    ref.onDispose(() {
      _deadline?.cancel();
      _progress?.cancel();
      // Lets anything waiting on a check let go.
      _pending?.complete(const UpdateCheckFailed());
      _pending = null;
    });
    return const UpdateSnapshot();
  }

  /// Looks for an update once per launch. One the user already postponed for
  /// this version waits in Settings instead of interrupting them again.
  Future<void> checkOnLaunch() async {
    final service = ref.read(updateServiceProvider);
    if (!service.supported) return;
    final report = await _check();
    if (!ref.mounted || report is! UpdateFound) return;
    final offer = report.offer;
    final postponed = offer.required ? null : await _postponed();
    if (ref.mounted && offer.token != postponed) _show(offer);
  }

  /// Checks again and opens the dialog when an update is found.
  Future<void> checkNow() async {
    if (state.checking) return;
    final report = await _check();
    if (ref.mounted && report is UpdateFound) _show(report.offer);
  }

  /// Opens the dialog for the version found by the last check.
  void open() {
    final report = state.report;
    if (report is UpdateFound) _show(report.offer);
  }

  /// "Not now": closes the dialog and, unless the update is required, keeps it
  /// from opening by itself for this version.
  Future<void> postpone() async {
    final offer = state.prompt?.offer;
    _setPrompt(null);
    if (offer == null || offer.required) return;
    try {
      // Kept on this device: another device may already be up to date.
      final database = await ref.read(databaseProvider.future);
      await LocalPreferenceStore(database)
          .write(_postponedKey, {'token': offer.token});
    } catch (_) {
      // The choice could not be saved, so the dialog may return next launch.
    }
  }

  /// Closes the dialog while a download keeps running in the background.
  void hide() => _setPrompt(null);

  /// Takes the next step of the update on screen.
  Future<void> start() async {
    final prompt = state.prompt;
    if (prompt == null || prompt.busy) return;
    final offer = prompt.offer;
    final service = ref.read(updateServiceProvider);
    _setPrompt(UpdatePromptState(offer, progress: prompt.progress, busy: true));
    switch (offer.stage) {
      case UpdateStage.offered:
        if (offer.flow == UpdateFlow.flexible) {
          await _downloaded(offer, await service.download(offer));
        } else {
          await _opened(offer, await service.updateNow(offer));
        }
      case UpdateStage.readyToInstall:
        final installed =
            await service.restart(offer) == UpdateOutcome.accepted;
        if (ref.mounted) {
          _setPrompt(
            installed
                ? UpdatePromptState(offer.at(UpdateStage.installing))
                : UpdatePromptState(
                    offer,
                    error: 'The update could not be installed. Try again.',
                  ),
          );
        }
      case UpdateStage.downloading:
      case UpdateStage.installing:
        break;
    }
  }

  Future<void> _downloaded(UpdateOffer offer, UpdateOutcome outcome) async {
    if (!ref.mounted) return;
    switch (outcome) {
      case UpdateOutcome.accepted:
        final downloading = offer.at(UpdateStage.downloading);
        _track(downloading);
        _setPrompt(UpdatePromptState(downloading));
      case UpdateOutcome.declined:
        await postpone();
      case UpdateOutcome.permissionNeeded:
      case UpdateOutcome.failed:
        _setPrompt(
          UpdatePromptState(
            offer,
            error: 'The update could not start. Try again.',
          ),
        );
    }
  }

  Future<void> _opened(UpdateOffer offer, UpdateOutcome outcome) async {
    if (!ref.mounted) return;
    if (outcome == UpdateOutcome.accepted) {
      // The App Store sheet has closed. Google Play is installing and will
      // restart the app.
      if (offer.flow == UpdateFlow.standalone) {
        // Opening the installer does not confirm that the app was updated.
        hide();
      } else if (offer.flow == UpdateFlow.appStore) {
        await postpone();
      } else {
        _setPrompt(UpdatePromptState(offer.at(UpdateStage.installing)));
      }
      return;
    }
    // A required update stays on screen when the user backs out of it.
    if (outcome == UpdateOutcome.declined && !offer.required) {
      await postpone();
      return;
    }
    _setPrompt(
      UpdatePromptState(
        offer,
        error: switch (outcome) {
          UpdateOutcome.permissionNeeded => 'Allow installs from Vest AI in Android settings, then tap Update again.',
          _ when offer.flow == UpdateFlow.standalone =>
            'Could not download, verify or open the APK. Try again.',
          UpdateOutcome.declined =>
            'This update is required. Install it to continue.',
          _ when offer.flow == UpdateFlow.appStore =>
            'The App Store page could not open. Try again.',
          _ => 'The update could not start. Try again.',
        },
      ),
    );
  }

  /// Follows a download that is already running so the dialog can report it.
  void _track(UpdateOffer offer) {
    if (_progress != null) return;
    _progress = ref.read(updateServiceProvider).installs.listen(
      (install) {
        if (!ref.mounted) return;
        switch (install.stage) {
          case InstallStage.downloading:
            if (state.prompt != null) {
              _setPrompt(
                UpdatePromptState(
                  offer.at(UpdateStage.downloading),
                  progress: install.progress,
                ),
              );
            }
          case InstallStage.readyToInstall:
            final ready = offer.at(UpdateStage.readyToInstall);
            if (state.prompt?.offer.stage != UpdateStage.readyToInstall) {
              _setPrompt(UpdatePromptState(ready));
            }
          case InstallStage.failed:
            _progress?.cancel();
            _progress = null;
            if (state.prompt != null) {
              _setPrompt(
                UpdatePromptState(
                  offer.at(UpdateStage.offered),
                  error: 'The download stopped. Try again.',
                ),
              );
            } else {
              state = UpdateSnapshot(
                report: UpdateFound(offer.at(UpdateStage.offered)),
              );
            }
        }
      },
      // Progress is a courtesy; the store screens work without it.
      onError: (Object _) {},
    );
  }

  void _show(UpdateOffer offer) {
    if (offer.stage != UpdateStage.offered) _track(offer);
    _setPrompt(UpdatePromptState(offer));
  }

  void _setPrompt(UpdatePromptState? prompt) {
    state = UpdateSnapshot(
      // Settings must reopen the latest stage even after the dialog closes.
      report: prompt == null ? state.report : UpdateFound(prompt.offer),
      checking: state.checking,
      prompt: prompt,
    );
  }

  /// Asks the store, ending as unreachable if it does not answer in time.
  Future<UpdateReport> _check() {
    if (_pending case final pending?) return pending.future;
    final done = _pending = Completer<UpdateReport>();
    void finish(UpdateReport report) {
      // A timed-out request may answer while a retry is in flight.
      if (_pending != done) return;
      _pending = null;
      _deadline?.cancel();
      _deadline = null;
      state = UpdateSnapshot(report: report, prompt: state.prompt);
      done.complete(report);
    }

    _deadline = Timer(_checkTimeout, () => finish(const UpdateCheckFailed()));
    state = UpdateSnapshot(
      report: state.report,
      checking: true,
      prompt: state.prompt,
    );
    unawaited(
      ref
          .read(updateServiceProvider)
          .check()
          .then(
            finish,
            onError: (Object _) => finish(const UpdateCheckFailed()),
          ),
    );
    return done.future;
  }

  Future<String?> _postponed() async {
    try {
      final store = LocalPreferenceStore(
        await ref.read(databaseProvider.future),
      );
      return (await store.watch(_postponedKey).first)?['token'] as String?;
    } catch (_) {
      // Not knowing must not keep an update from showing.
      return null;
    }
  }
}
