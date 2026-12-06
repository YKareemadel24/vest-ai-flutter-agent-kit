import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme.dart';
import '../../data/wardrobe_providers.dart';
import '../weather/preference_store.dart';

const _preferenceKey = 'welcomeGuide';
final guideSeenProvider = FutureProvider<bool>((ref) async {
  final store = LocalPreferenceStore(await ref.watch(databaseProvider.future));
  return (await store.watch(_preferenceKey).first)?['seen'] == true;
});

class WelcomeGuide extends ConsumerStatefulWidget {
  const WelcomeGuide({super.key, required this.atHome, required this.child});
  final bool atHome;
  final Widget child;

  @override
  ConsumerState<WelcomeGuide> createState() => _WelcomeGuideState();
}

class _WelcomeGuideState extends ConsumerState<WelcomeGuide> {
  static const steps = [
    (
      Icons.checkroom,
      'Start your wardrobe',
      'Open Add to photograph a piece or choose a photo. Review its details and save it to your wardrobe.',
    ),
    (
      Icons.style_outlined,
      'Build an outfit',
      'Open Wardrobe to put your saved pieces together. Give the outfit a name so you can find it again.',
    ),
    (
      Icons.calendar_month_outlined,
      'Plan what to wear',
      'Choose a day in Calendar and add an outfit. Open that day again whenever you want to change the plan.',
    ),
  ];
  int step = 0;
  bool saving = false;
  bool dismissed = false;

  Future<void> finish() async {
    if (saving) return;
    setState(() => saving = true);
    try {
      final store = LocalPreferenceStore(
        await ref.read(databaseProvider.future),
      );
      await store.write(_preferenceKey, {'seen': true});
      if (mounted) ref.invalidate(guideSeenProvider);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Your choice could not be saved. The guide may appear again.',
            ),
          ),
        );
      }
    }
    if (mounted) setState(() => dismissed = true);
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.atHome || dismissed) return widget.child;
    return ref
        .watch(guideSeenProvider)
        .when(
          error: (_, _) => widget.child,
          loading: () => const Scaffold(
            body: Center(
              child: CircularProgressIndicator(semanticsLabel: 'Opening Home'),
            ),
          ),
          data: (seen) {
            if (seen) return widget.child;
            final (icon, title, description) = steps[step];
            final theme = Theme.of(context).textTheme;
            return Scaffold(
              body: SafeArea(
                child: Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(24),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 420),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text('Welcome to Vest AI', style: theme.titleLarge),
                          const SizedBox(height: 24),
                          Align(
                            alignment: AlignmentDirectional.centerStart,
                            child: CircleAvatar(
                              radius: 32,
                              backgroundColor: AppColors.primarySoft,
                              child: Icon(
                                icon,
                                color: AppColors.inkWarm,
                                size: 32,
                              ),
                            ),
                          ),
                          const SizedBox(height: 16),
                          Semantics(
                            liveRegion: true,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('Step ${step + 1} of ${steps.length}'),
                                const SizedBox(height: 8),
                                Text(title, style: theme.headlineSmall),
                                const SizedBox(height: 8),
                                Text(description, style: theme.bodyLarge),
                              ],
                            ),
                          ),
                          const SizedBox(height: 24),
                          FilledButton(
                            onPressed: saving
                                ? null
                                : step == steps.length - 1
                                ? finish
                                : () => setState(() => step++),
                            child: const Text('Continue'),
                          ),
                          TextButton(
                            onPressed: saving ? null : finish,
                            child: const Text('Skip'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        );
  }
}
