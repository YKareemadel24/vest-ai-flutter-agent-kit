import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:in_app_update_flutter/in_app_update_flutter.dart';

part 'github_updates.dart';

/// How an update reaches this device.
enum UpdateFlow {
  /// Google Play downloads it in the background while the app stays in use.
  flexible,

  /// Google Play blocks the app until the update is installed.
  immediate,

  /// The App Store sheet opens inside the app.
  appStore,

  standalone,
}

/// Where an update already is when it is offered.
enum UpdateStage { offered, downloading, readyToInstall, installing }

/// An update the user can install.
class UpdateOffer {
  const UpdateOffer({
    required this.flow,
    required this.token,
    this.version,
    this.storeId,
    this.required = false,
    this.stage = UpdateStage.offered,
  });

  final UpdateFlow flow;

  /// Identifies the store version, so a postponed update stays postponed.
  final String token;

  /// The readable version, when the store reports one.
  final String? version;

  /// The store's numeric listing, used to open the App Store sheet.
  final String? storeId;

  /// A critical update the store says must be installed. It cannot be postponed.
  final bool required;
  final UpdateStage stage;

  UpdateOffer at(UpdateStage stage) => UpdateOffer(
    flow: flow,
    token: token,
    version: version,
    storeId: storeId,
    required: required,
    stage: stage,
  );
}

/// What the store said on the last check.
sealed class UpdateReport {
  const UpdateReport();
}

class UpdateFound extends UpdateReport {
  const UpdateFound(this.offer);
  final UpdateOffer offer;
}

class UpToDate extends UpdateReport {
  const UpToDate();
}

/// A newer version exists, but this device's system is too old for it.
class UpdateIncompatible extends UpdateReport {
  const UpdateIncompatible(this.version, this.minimumOsVersion);
  final String version;
  final String? minimumOsVersion;
}

/// The store could not be asked, so nothing is known either way.
class UpdateCheckFailed extends UpdateReport {
  const UpdateCheckFailed();
}

enum InstallStage { downloading, readyToInstall, failed }

/// Progress of an update that is downloading.
class InstallState {
  const InstallState(this.stage, {this.progress});
  final InstallStage stage;

  /// 0 to 1, or null while the size is unknown.
  final double? progress;
}

/// How a store flow ended.
enum UpdateOutcome { accepted, declined, failed, permissionNeeded }

abstract interface class UpdateService {
  /// False where the stores offer no in-app update, such as web and desktop.
  bool get supported;
  Future<UpdateReport> check();

  /// Android flexible update: asks the user to accept, then downloads in the
  /// background and reports through [installs].
  Future<UpdateOutcome> download(UpdateOffer offer);
  Stream<InstallState> get installs;

  /// Android flexible update: installs a finished download. The app restarts.
  Future<UpdateOutcome> restart(UpdateOffer offer);

  /// Android immediate update, or the App Store sheet on iOS.
  Future<UpdateOutcome> updateNow(UpdateOffer offer);
}

final updateServiceProvider = Provider<UpdateService>((ref) {
  if (!kIsWeb &&
      defaultTargetPlatform == TargetPlatform.android &&
      const bool.fromEnvironment('VEST_STANDALONE')) {
    final client = http.Client();
    ref.onDispose(client.close);
    return GithubUpdates(client);
  }
  return PlayStoreUpdates();
});

/// Talks to Google Play and the App Store through `in_app_update_flutter`.
/// Every failure comes back as a result, so a store problem never throws
/// into the interface.
class PlayStoreUpdates implements UpdateService {
  static final _plugin = InAppUpdateFlutter();

  @override
  bool get supported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  @override
  Future<UpdateReport> check() async {
    if (!supported) return const UpdateCheckFailed();
    try {
      return switch (defaultTargetPlatform) {
        TargetPlatform.android => androidReport(
          await _plugin.checkUpdateAndroid(),
        ),
        _ => iosReport(await _plugin.checkUpdateIos()),
      };
    } catch (_) {
      return const UpdateCheckFailed();
    }
  }

  @override
  Future<UpdateOutcome> download(UpdateOffer offer) =>
      _outcome(_plugin.startFlexibleUpdateAndroid());

  @override
  Stream<InstallState> get installs => _plugin.installStateStreamAndroid.map(
    (state) => switch (state.status) {
      InstallStatusAndroid.downloaded => const InstallState(
        InstallStage.readyToInstall,
      ),
      InstallStatusAndroid.failed ||
      InstallStatusAndroid.canceled => const InstallState(InstallStage.failed),
      _ => InstallState(
        InstallStage.downloading,
        progress: state.totalBytesToDownload > 0
            ? (state.bytesDownloaded / state.totalBytesToDownload).clamp(
                0.0,
                1.0,
              )
            : null,
      ),
    },
  );

  @override
  Future<UpdateOutcome> restart(UpdateOffer offer) async {
    try {
      await _plugin.completeUpdateAndroid();
      return UpdateOutcome.accepted;
    } catch (_) {
      return UpdateOutcome.failed;
    }
  }

  @override
  Future<UpdateOutcome> updateNow(UpdateOffer offer) async {
    final storeId = offer.storeId;
    if (offer.flow == UpdateFlow.appStore) {
      if (storeId == null) return UpdateOutcome.failed;
      try {
        await _plugin.showUpdateForIos(appStoreId: storeId);
        return UpdateOutcome.accepted;
      } catch (_) {
        return UpdateOutcome.failed;
      }
    }
    return _outcome(_plugin.startImmediateUpdateAndroid());
  }

  static Future<UpdateOutcome> _outcome(
    Future<UpdateResultAndroid> flow,
  ) async {
    try {
      return switch (await flow) {
        UpdateResultAndroid.success => UpdateOutcome.accepted,
        UpdateResultAndroid.userCanceled => UpdateOutcome.declined,
        UpdateResultAndroid.inAppUpdateFailed => UpdateOutcome.failed,
      };
    } catch (_) {
      return UpdateOutcome.failed;
    }
  }
}

/// Google's guidance: priority 5 is a critical update, and a flow the store
/// already started has to be resumed. Anything lower may download in the
/// background. A download from an earlier launch is picked up where it is.
UpdateReport androidReport(AppUpdateInfoAndroid info) {
  final availability = info.updateAvailability;
  final token = 'a:${info.availableVersionCode}';
  if (availability ==
      UpdateAvailabilityAndroid.developerTriggeredUpdateInProgress) {
    return UpdateFound(
      UpdateOffer(flow: UpdateFlow.immediate, required: true, token: token),
    );
  }
  if (availability == UpdateAvailabilityAndroid.updateNotAvailable) {
    return const UpToDate();
  }
  if (availability == UpdateAvailabilityAndroid.unknown) {
    return const UpdateCheckFailed();
  }
  // Play may disallow starting a new flow while a download is in progress.
  final stage = switch (info.installStatus) {
    InstallStatusAndroid.downloaded => UpdateStage.readyToInstall,
    InstallStatusAndroid.pending ||
    InstallStatusAndroid.downloading => UpdateStage.downloading,
    _ => UpdateStage.offered,
  };
  if (stage != UpdateStage.offered) {
    return UpdateFound(
      UpdateOffer(flow: UpdateFlow.flexible, token: token, stage: stage),
    );
  }
  if (!info.isImmediateUpdateAllowed && !info.isFlexibleUpdateAllowed) {
    return const UpdateCheckFailed();
  }
  final required = info.isImmediateUpdateAllowed && info.updatePriority >= 5;
  return UpdateFound(
    UpdateOffer(
      flow: required || !info.isFlexibleUpdateAllowed
          ? UpdateFlow.immediate
          : UpdateFlow.flexible,
      required: required,
      token: token,
    ),
  );
}

/// The App Store has no blocking flow, so an update is always offered.
UpdateReport iosReport(AppUpdateInfoIos info) =>
    switch (info.updateAvailability) {
      UpdateAvailabilityIos.updateAvailable => UpdateFound(
        UpdateOffer(
          flow: UpdateFlow.appStore,
          token: 'i:${info.storeVersion}',
          version: info.storeVersion,
          storeId: info.appStoreId,
        ),
      ),
      UpdateAvailabilityIos.updateIncompatible => UpdateIncompatible(
        info.storeVersion,
        info.minimumOsVersion,
      ),
      UpdateAvailabilityIos.updateNotAvailable ||
      UpdateAvailabilityIos.installedNewer => const UpToDate(),
    };
