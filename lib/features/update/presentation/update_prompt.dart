import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/update_controller.dart';

/// Opens the update dialog above every route while one is due.
class UpdatePrompt extends ConsumerStatefulWidget {
  const UpdatePrompt({
    super.key,
    required this.navigatorKey,
    required this.child,
  });
  final GlobalKey<NavigatorState> navigatorKey;
  final Widget child;

  @override
  ConsumerState<UpdatePrompt> createState() => _UpdatePromptState();
}

class _UpdatePromptState extends ConsumerState<UpdatePrompt> {
  bool open = false;
  bool scheduled = false;
  int attempts = 0;
  UpdateStage? shown;

  @override
  void initState() {
    super.initState();
    ref.listenManual(
      updateControllerProvider.select((snapshot) => snapshot.prompt),
      (_, prompt) {
        if (prompt != null) _schedule();
      },
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        unawaited(ref.read(updateControllerProvider.notifier).checkOnLaunch());
      }
    });
  }

  // A dialog is pushed once per change, outside build. The navigator is a
  // descendant of this widget, so on first launch a prompt can be waiting
  // before there is anything to show it on.
  void _schedule() {
    if (scheduled) return;
    scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      scheduled = false;
      if (!mounted || open) return;
      final prompt = ref.read(updateControllerProvider).prompt;
      if (prompt == null) return;
      if (widget.navigatorKey.currentContext == null) {
        // Rebuilding asks again next frame, until the navigator is on screen.
        if (attempts++ < 120) setState(() {});
        return;
      }
      attempts = 0;
      shown = prompt.offer.stage;
      await _show(prompt.offer.required);
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  @override
  Widget build(BuildContext context) {
    if (!open && ref.read(updateControllerProvider).prompt != null) _schedule();
    return widget.child;
  }

  Future<void> _show(bool required) async {
    final context = widget.navigatorKey.currentContext;
    if (context == null) return;
    open = true;
    try {
      await showDialog<void>(
        context: context,
        barrierDismissible: !required,
        builder: (_) => const UpdateDialog(),
      );
    } finally {
      open = false;
    }
    if (!mounted) return;
    final prompt = ref.read(updateControllerProvider).prompt;
    // The dialog closes with its prompt. Otherwise the user dismissed it, or a
    // route change took it: a later stage is shown, a required update comes
    // back, and any other one waits in Settings.
    if (prompt == null) return;
    final later = prompt.offer.stage != shown;
    if (later || prompt.offer.required) {
      _schedule();
      return;
    }
    unawaited(ref.read(updateControllerProvider.notifier).postpone());
  }
}

class UpdateDialog extends ConsumerWidget {
  const UpdateDialog({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final prompt = ref.watch(
      updateControllerProvider.select((snapshot) => snapshot.prompt),
    );
    // The controller closed the prompt, so the dialog closes with it. One
    // already dismissed by a tap outside or the back button is on its way
    // out, and popping again would take the page behind it.
    if (prompt == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!context.mounted) return;
        final route = ModalRoute.of(context);
        if (route != null && route.isCurrent) Navigator.of(context).pop();
      });
      return const SizedBox.shrink();
    }
    final offer = prompt.offer;
    final controller = ref.read(updateControllerProvider.notifier);
    final (title, message) = _describe(offer);
    final percent = prompt.progress == null
        ? null
        : (prompt.progress! * 100).round();
    final later = !prompt.busy ? controller.postpone : null;
    return PopScope(
      canPop:
          !offer.required &&
          !(offer.flow == UpdateFlow.standalone && prompt.busy),
      child: AlertDialog(
        scrollable: true,
        title: Text(title),
        content: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(message),
            if (offer.flow == UpdateFlow.standalone && prompt.busy) ...[
              const SizedBox(height: 16),
              const LinearProgressIndicator(
                semanticsLabel: 'Downloading and verifying update',
              ),
            ],
            if (offer.stage case UpdateStage.downloading) ...[
              const SizedBox(height: 16),
              Semantics(
                label: percent == null
                    ? 'Downloading update'
                    : 'Downloading update, $percent percent',
                child: ExcludeSemantics(
                  child: LinearProgressIndicator(value: prompt.progress),
                ),
              ),
              if (percent != null) ...[
                const SizedBox(height: 4),
                Text(
                  '$percent%',
                  style: Theme.of(context).textTheme.bodySmall,
                  textAlign: TextAlign.end,
                ),
              ],
            ],
            if (offer.stage case UpdateStage.installing) ...[
              const SizedBox(height: 16),
              const LinearProgressIndicator(
                semanticsLabel: 'Installing update',
              ),
            ],
            if (prompt.error case final error?) ...[
              const SizedBox(height: 12),
              Semantics(
                liveRegion: true,
                child: Text(
                  error,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            ],
          ],
        ),
        actions: [
          if (offer.stage == UpdateStage.offered && !offer.required)
            TextButton(onPressed: later, child: const Text('Not now')),
          if (offer.stage == UpdateStage.downloading)
            TextButton(
              onPressed: prompt.busy ? null : controller.hide,
              child: const Text('Continue'),
            ),
          if (offer.stage == UpdateStage.readyToInstall)
            TextButton(onPressed: later, child: const Text('Later')),
          if (offer.stage == UpdateStage.offered ||
              offer.stage == UpdateStage.readyToInstall)
            FilledButton(
              onPressed: prompt.busy ? null : controller.start,
              child: Text(
                offer.stage == UpdateStage.readyToInstall
                    ? 'Restart'
                    : 'Update',
              ),
            ),
        ],
      ),
    );
  }
}

(String, String) _describe(UpdateOffer offer) => switch (offer.stage) {
  UpdateStage.installing => (
    'Installing update',
    'Vest AI will restart when the new version is ready.',
  ),
  UpdateStage.readyToInstall => (
    'Update ready',
    'The new version is downloaded. Vest AI will restart to install it.',
  ),
  UpdateStage.downloading => (
    'Downloading update',
    'The new version is downloading in the background. You can keep using Vest AI.',
  ),
  UpdateStage.offered => switch (offer.flow) {
    UpdateFlow.standalone => (
      'Update available',
      'Download ${offer.version} from GitHub? Android may ask you to allow installs from Vest AI. You confirm the installation.',
    ),
    UpdateFlow.appStore => (
      'Update available',
      'Version ${offer.version} is available on the App Store.',
    ),
    UpdateFlow.flexible => (
      'Update available',
      'A new version is ready. Download it in the background while you keep using Vest AI.',
    ),
    UpdateFlow.immediate when offer.required => (
      'Update required',
      'This version of Vest AI needs an update before you can continue.',
    ),
    UpdateFlow.immediate => (
      'Update available',
      'A new version is ready. Vest AI will restart to install it.',
    ),
  },
};
