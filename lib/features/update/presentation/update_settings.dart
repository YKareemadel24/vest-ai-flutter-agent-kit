import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/update_controller.dart';

/// The Settings card that checks for updates and opens the update dialog.
class UpdateSettings extends ConsumerWidget {
  const UpdateSettings({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Web and desktop have no store to ask.
    if (!ref.watch(
      updateServiceProvider.select((service) => service.supported),
    )) {
      return const SizedBox.shrink();
    }
    final snapshot = ref.watch(updateControllerProvider);
    final controller = ref.read(updateControllerProvider.notifier);
    final (status, label, action) = switch (snapshot.report) {
      UpdateFound(:final offer) => (
        offer.version == null
            ? 'A new version is available.'
            : 'Version ${offer.version} is available.',
        'Update',
        controller.open,
      ),
      UpToDate() => (
        'You have the latest version.',
        'Check',
        controller.checkNow,
      ),
      NoPublishedRelease() => (
        'No public GitHub release was found.',
        'Check',
        controller.checkNow,
      ),
      UpdateIncompatible(:final version, :final minimumOsVersion) => (
        minimumOsVersion == null
            ? 'Version $version is not available on this device.'
            : 'Version $version needs iOS $minimumOsVersion. This device has the latest version it supports.',
        'Check',
        controller.checkNow,
      ),
      UpdateCheckFailed() => (
        'Could not check for updates. Check your connection and try again.',
        'Try again',
        controller.checkNow,
      ),
      null => ('Check for a new version.', 'Check', controller.checkNow),
    };
    return ListTile(
      leading: const Icon(Icons.system_update_outlined),
      title: const Text('App update'),
      subtitle: Text(snapshot.checking ? 'Checking for updates…' : status),
      trailing: snapshot.checking
          ? const SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                semanticsLabel: 'Checking for updates',
              ),
            )
          : TextButton(onPressed: action, child: Text(label)),
    );
  }
}
