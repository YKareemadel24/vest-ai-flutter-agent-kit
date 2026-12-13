import 'dart:async';

import 'package:ai_wardrobe_app/app/router.dart';
import 'package:ai_wardrobe_app/features/update/application/update_controller.dart';
import 'package:ai_wardrobe_app/features/update/presentation/update_prompt.dart';
import 'package:ai_wardrobe_app/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:in_app_update_flutter/in_app_update_flutter.dart';

import 'test_app.dart';

AppUpdateInfoAndroid play({
  UpdateAvailabilityAndroid availability =
      UpdateAvailabilityAndroid.updateAvailable,
  int priority = 0,
  bool immediate = true,
  bool flexible = true,
  InstallStatusAndroid install = InstallStatusAndroid.unknown,
}) => AppUpdateInfoAndroid(
  updateAvailability: availability,
  availableVersionCode: 12,
  updatePriority: priority,
  isImmediateUpdateAllowed: immediate,
  isFlexibleUpdateAllowed: flexible,
  installStatus: install,
);

AppUpdateInfoIos store(UpdateAvailabilityIos availability) => AppUpdateInfoIos(
  updateAvailability: availability,
  installedVersion: '2.1.0',
  storeVersion: '2.2.0',
  appStoreId: '1234567890',
  storeUrl: 'https://apps.apple.com/app/id1234567890',
  country: 'eg',
);

const flexible = UpdateOffer(flow: UpdateFlow.flexible, token: 'a:12');
const required = UpdateOffer(
  flow: UpdateFlow.immediate,
  token: 'a:13',
  required: true,
);
const appStore = UpdateOffer(
  flow: UpdateFlow.appStore,
  token: 'i:2.2.0',
  version: '2.2.0',
  storeId: '1234567890',
);

/// Settles frames without waiting for an endless progress bar to finish. The
/// extra frames let store events arrive and their dialog open.
Future<void> settle(WidgetTester tester) async {
  for (var frame = 0; frame < 4; frame++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

Future<void> launch(WidgetTester tester, FakeUpdateService updates) async {
  await tester.binding.setSurfaceSize(const Size(394, 820));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  addTearDown(updates.progress.close);
  await tester.pumpWidget(testApp(updates: updates));
  await tester.pumpAndSettle();
}

Future<void> tap(WidgetTester tester, String label) async {
  await tester.tap(find.text(label));
  await settle(tester);
}

/// Opens Settings and scrolls to its last cards, where the update card lives.
Future<void> openSettings(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Settings'));
  await settle(tester);
  final scrollable = find.byType(Scrollable).first;
  for (var step = 0; step < 8; step++) {
    await tester.drag(scrollable, const Offset(0, -600));
  }
  await settle(tester);
}

UpdateController controllerOf(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(WardrobeApp)))
        .read(updateControllerProvider.notifier);

void main() {
  testWidgets(
    'Settings distinguishes a missing GitHub release from a failed check',
    (tester) async {
      final updates = FakeUpdateService(
        supported: true,
        report: const NoPublishedRelease(),
      );
      await launch(tester, updates);
      await openSettings(tester);
      expect(find.text('No public GitHub release was found.'), findsOneWidget);
      updates.report = const UpToDate();
      await tap(tester, 'Check');
      expect(find.text('You have the latest version.'), findsOneWidget);
    },
  );

  testWidgets('standalone APK permission and confirmation stay recoverable', (
    tester,
  ) async {
    final updates = FakeUpdateService(
      supported: true,
      report: const UpdateFound(
        UpdateOffer(
          flow: UpdateFlow.standalone,
          token: 'apk:42',
          version: 'v1.2.3',
        ),
      ),
    )..outcome = UpdateOutcome.permissionNeeded;
    await launch(tester, updates);
    expect(find.textContaining('v1.2.3 from GitHub'), findsOneWidget);
    await tap(tester, 'Update');
    expect(find.textContaining('Allow installs'), findsOneWidget);
    updates.outcome = UpdateOutcome.failed;
    await tap(tester, 'Update');
    expect(find.textContaining('Could not download'), findsOneWidget);
    updates.outcome = UpdateOutcome.accepted;
    await tap(tester, 'Update');
    expect(find.byType(UpdateDialog), findsNothing);
    await openSettings(tester);
    expect(find.text('Version v1.2.3 is available.'), findsOneWidget);
    expect(updates.downloads, isEmpty);
  });

  test('Google Play: a critical update blocks and others download in the background', () {
    final critical = androidReport(play(priority: 5)) as UpdateFound;
    expect(critical.offer.required, isTrue);
    expect(critical.offer.flow, UpdateFlow.immediate);

    final background = androidReport(play()) as UpdateFound;
    expect(background.offer.flow, UpdateFlow.flexible);
    expect(background.offer.required, isFalse);
    expect(background.offer.token, 'a:12');
    expect(background.offer.stage, UpdateStage.offered);

    final onlyImmediate = androidReport(play(flexible: false)) as UpdateFound;
    expect(onlyImmediate.offer.flow, UpdateFlow.immediate);
    expect(onlyImmediate.offer.required, isFalse);

    expect(
      androidReport(play(immediate: false, flexible: false)),
      isA<UpdateCheckFailed>(),
    );
    expect(
      androidReport(play(availability: UpdateAvailabilityAndroid.unknown)),
      isA<UpdateCheckFailed>(),
    );
    expect(
      androidReport(
        play(availability: UpdateAvailabilityAndroid.updateNotAvailable),
      ),
      isA<UpToDate>(),
    );
  });

  test(
    'Google Play: an update from an earlier launch continues where it is',
    () {
      final downloaded = androidReport(
        play(
          install: InstallStatusAndroid.downloaded,
          immediate: false,
          flexible: false,
        ),
      ) as UpdateFound;
      expect(downloaded.offer.stage, UpdateStage.readyToInstall);
      final midway = androidReport(
        play(install: InstallStatusAndroid.downloading),
      ) as UpdateFound;
      expect(midway.offer.stage, UpdateStage.downloading);

      final resumed = androidReport(
        play(
          availability:
              UpdateAvailabilityAndroid.developerTriggeredUpdateInProgress,
        ),
      ) as UpdateFound;
      expect(resumed.offer.required, isTrue);
      expect(resumed.offer.flow, UpdateFlow.immediate);
    },
  );

  test('App Store: an update names its version and can be postponed', () {
    final found =
        iosReport(store(UpdateAvailabilityIos.updateAvailable)) as UpdateFound;
    expect(found.offer.flow, UpdateFlow.appStore);
    expect(found.offer.version, '2.2.0');
    expect(found.offer.storeId, '1234567890');
    expect(found.offer.token, 'i:2.2.0');
    expect(found.offer.required, isFalse);

    expect(
      iosReport(store(UpdateAvailabilityIos.updateNotAvailable)),
      isA<UpToDate>(),
    );
    expect(
      iosReport(store(UpdateAvailabilityIos.installedNewer)),
      isA<UpToDate>(),
    );
    expect(
      iosReport(store(UpdateAvailabilityIos.updateIncompatible)),
      isA<UpdateIncompatible>(),
    );
  });

  test('a store that cannot be reached comes back as a result', () async {
    final service = PlayStoreUpdates();
    // The test host has no Google Play or App Store, like a device without them.
    expect(await service.check(), isA<UpdateCheckFailed>());
    expect(await service.download(flexible), UpdateOutcome.failed);
    expect(await service.restart(flexible), UpdateOutcome.failed);
    expect(await service.updateNow(required), UpdateOutcome.failed);
  });

  testWidgets('a background update downloads, then offers a restart', (
    tester,
  ) async {
    final updates = FakeUpdateService(
      supported: true,
      report: const UpdateFound(flexible),
    );
    await launch(tester, updates);
    expect(updates.checks, 1);
    expect(find.text('Update available'), findsOneWidget);
    expect(find.text('Not now'), findsOneWidget);

    await tap(tester, 'Update');
    expect(updates.downloads.single.token, 'a:12');
    expect(find.text('Downloading update'), findsOneWidget);

    // The app stays usable while the download continues.
    await tap(tester, 'Continue');
    expect(find.text('Downloading update'), findsNothing);
    updates.progress.add(
      const InstallState(InstallStage.downloading, progress: 0.4),
    );
    await settle(tester);
    expect(find.text('Downloading update'), findsNothing);

    updates.progress.add(const InstallState(InstallStage.readyToInstall));
    await settle(tester);
    expect(find.text('Update ready'), findsOneWidget);
    expect(find.text('Later'), findsOneWidget);

    await tap(tester, 'Later');
    await openSettings(tester);
    await tap(tester, 'Update');
    expect(find.text('Update ready'), findsOneWidget);
    expect(updates.downloads, hasLength(1));
    await tap(tester, 'Restart');
    expect(updates.restarts.single.token, 'a:12');
    expect(find.text('Installing update'), findsOneWidget);
    expect(find.text('Not now'), findsNothing);
  });

  testWidgets('Not now keeps that version away until the user asks', (
    tester,
  ) async {
    final updates = FakeUpdateService(
      supported: true,
      report: const UpdateFound(flexible),
    );
    await launch(tester, updates);
    await tap(tester, 'Not now');
    expect(find.text('Update available'), findsNothing);

    final controller = controllerOf(tester);
    // The check reads storage, so it finishes while frames are pumped.
    Future<void> relaunch() async {
      unawaited(controller.checkOnLaunch());
      await settle(tester);
    }

    await relaunch();
    expect(updates.checks, 2);
    expect(find.text('Update available'), findsNothing);

    // A later version is news again.
    updates.report = const UpdateFound(
      UpdateOffer(flow: UpdateFlow.flexible, token: 'a:13'),
    );
    await relaunch();
    expect(find.text('Update available'), findsOneWidget);

    // Tapping outside the dialog postpones it too.
    await tester.tapAt(const Offset(20, 790));
    await settle(tester);
    expect(find.text('Update available'), findsNothing);
    await relaunch();
    expect(find.text('Update available'), findsNothing);
  });

  testWidgets('a required update cannot be put off', (tester) async {
    final updates = FakeUpdateService(
      supported: true,
      report: const UpdateFound(required),
    );
    await launch(tester, updates);
    expect(find.text('Update required'), findsOneWidget);
    expect(find.text('Not now'), findsNothing);

    await tester.tapAt(const Offset(20, 790));
    await settle(tester);
    expect(find.text('Update required'), findsOneWidget);

    final navigator = tester.state<NavigatorState>(
      find.byType(Navigator).first,
    );
    expect(await navigator.maybePop(), isTrue);
    await settle(tester);
    expect(find.text('Update required'), findsOneWidget);

    // A route change, such as a deep link, takes the dialog with it. A
    // required update comes straight back.
    ProviderScope.containerOf(tester.element(find.byType(WardrobeApp)))
        .read(routerProvider)
        .go('/calendar');
    await settle(tester);
    expect(find.text('Update required'), findsOneWidget);

    // Backing out of Google Play's screen leaves the update in place.
    updates.outcome = UpdateOutcome.declined;
    await tap(tester, 'Update');
    expect(updates.storeFlows.single.required, isTrue);
    expect(
      find.text('This update is required. Install it to continue.'),
      findsOneWidget,
    );
    expect(find.text('Update required'), findsOneWidget);

    updates.outcome = UpdateOutcome.accepted;
    await tap(tester, 'Update');
    expect(updates.storeFlows, hasLength(2));
    expect(find.text('Installing update'), findsOneWidget);
    expect(find.text('Update'), findsNothing);
  });

  testWidgets('the App Store sheet opens inside the app', (tester) async {
    final updates = FakeUpdateService(
      supported: true,
      report: const UpdateFound(appStore),
    );
    await launch(tester, updates);
    expect(
      find.text('Version 2.2.0 is available on the App Store.'),
      findsOneWidget,
    );
    await tap(tester, 'Update');
    expect(updates.storeFlows.single.storeId, '1234567890');
    expect(find.text('Update available'), findsNothing);
  });

  testWidgets('an update downloaded earlier is offered ready to install', (
    tester,
  ) async {
    final updates = FakeUpdateService(
      supported: true,
      report: const UpdateFound(
        UpdateOffer(
          flow: UpdateFlow.flexible,
          token: 'a:12',
          stage: UpdateStage.readyToInstall,
        ),
      ),
    );
    await launch(tester, updates);
    expect(find.text('Update ready'), findsOneWidget);

    // Google Play reports a finished download again to each new listener.
    updates.progress.add(const InstallState(InstallStage.readyToInstall));
    await settle(tester);
    expect(find.text('Update ready'), findsOneWidget);

    await tap(tester, 'Restart');
    expect(updates.restarts.single.stage, UpdateStage.readyToInstall);
  });

  testWidgets('a store failure keeps the update on screen to retry', (
    tester,
  ) async {
    final updates = FakeUpdateService(
      supported: true,
      report: const UpdateFound(flexible),
    )..outcome = UpdateOutcome.failed;
    await launch(tester, updates);
    await tap(tester, 'Update');
    expect(find.text('The update could not start. Try again.'), findsOneWidget);
    expect(find.text('Update'), findsOneWidget);

    updates.outcome = UpdateOutcome.accepted;
    await tap(tester, 'Update');
    expect(updates.downloads, hasLength(2));
    expect(find.text('Downloading update'), findsOneWidget);
  });

  testWidgets('Settings explains a failed check and recovers', (tester) async {
    final updates = FakeUpdateService(
      supported: true,
      report: const UpdateCheckFailed(),
    );
    await launch(tester, updates);
    expect(find.byType(UpdateDialog), findsNothing);

    await openSettings(tester);
    expect(find.text('App update'), findsOneWidget);
    expect(
      find.text(
        'Could not check for updates. Check your connection and try again.',
      ),
      findsOneWidget,
    );

    updates.report = const UpToDate();
    await tap(tester, 'Try again');
    expect(updates.checks, 2);
    expect(find.text('You have the latest version.'), findsOneWidget);

    updates.report = const UpdateFound(appStore);
    await tap(tester, 'Check');
    expect(
      find.text('Version 2.2.0 is available on the App Store.'),
      findsOneWidget,
    );

    // The card keeps offering it once the dialog is postponed.
    await tap(tester, 'Not now');
    expect(find.text('Version 2.2.0 is available.'), findsOneWidget);
    await tap(tester, 'Update');
    expect(
      find.text('Version 2.2.0 is available on the App Store.'),
      findsOneWidget,
    );
  });

  testWidgets('Settings explains an update this device cannot take', (
    tester,
  ) async {
    final updates = FakeUpdateService(
      supported: true,
      report: const UpdateIncompatible('2.2.0', '17.0'),
    );
    await launch(tester, updates);
    expect(find.byType(UpdateDialog), findsNothing);

    await openSettings(tester);
    expect(
      find.text(
        'Version 2.2.0 needs iOS 17.0. This device has the latest version it supports.',
      ),
      findsOneWidget,
    );
    expect(find.text('Update'), findsNothing);
    expect(find.text('Check'), findsOneWidget);
  });

  testWidgets('a store that never answers does not leave Settings waiting', (
    tester,
  ) async {
    final first = Completer<UpdateReport>();
    final updates = FakeUpdateService(supported: true)..pendingCheck = first;
    await launch(tester, updates);
    expect(find.byType(UpdateDialog), findsNothing);

    await openSettings(tester);
    expect(find.text('Checking for updates…'), findsOneWidget);

    await tester.pump(const Duration(seconds: 21));
    await settle(tester);
    expect(find.text('Checking for updates…'), findsNothing);
    expect(
      find.text(
        'Could not check for updates. Check your connection and try again.',
      ),
      findsOneWidget,
    );
    expect(find.text('Try again'), findsOneWidget);
    final retry = updates.pendingCheck = Completer<UpdateReport>();
    await tester.ensureVisible(find.text('Try again'));
    await settle(tester);
    await tap(tester, 'Try again');
    expect(updates.checks, 2);
    first.complete(const UpdateFound(required));
    await settle(tester);
    expect(find.text('Checking for updates…'), findsOneWidget);
    expect(find.byType(UpdateDialog), findsNothing);
    retry.complete(const UpToDate());
    await settle(tester);
    expect(find.text('You have the latest version.'), findsOneWidget);
  });

  testWidgets('nothing is asked where the stores offer no in-app update', (
    tester,
  ) async {
    final updates = FakeUpdateService();
    await launch(tester, updates);
    expect(updates.checks, 0);
    expect(find.byType(UpdateDialog), findsNothing);

    await openSettings(tester);
    expect(find.text('App update'), findsNothing);
  });
}
