import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'features/auth/cloud_account.dart';
import 'app/router.dart';
import 'core/theme.dart';
import 'core/widgets.dart';
import 'data/wardrobe_providers.dart';
import 'features/intake/data/clothing_photos.dart';
import 'features/update/presentation/update_prompt.dart';
import 'features/weather/style_preferences.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  const mode = String.fromEnvironment('APP_ENV', defaultValue: 'demo');
  if (mode == 'demo') {
    runApp(const ProviderScope(child: WardrobeApp(recoverOnStart: true)));
    return;
  }
  const url = String.fromEnvironment('SUPABASE_URL');
  const key = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');
  try {
    if (!['dev', 'prod'].contains(mode) ||
        !Uri.parse(url).hasAuthority ||
        key.isEmpty) {
      throw const FormatException('Missing account configuration');
    }
    await Supabase.initialize(url: url, publishableKey: key);
    runApp(
      CloudSessionGate(
        client: Supabase.instance.client,
        child: const WardrobeApp(),
      ),
    );
  } catch (_) {
    runApp(
      const MaterialApp(
        home: Scaffold(
          body: SafeArea(
            child: Center(
              child: Text(
                'Account service unavailable. Check the build configuration and restart.',
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class WardrobeApp extends ConsumerWidget {
  const WardrobeApp({super.key, this.recoverOnStart = false});
  final bool recoverOnStart;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(routerProvider);
    if (recoverOnStart) {
      ref.listen(wardrobeSnapshotProvider, (previous, next) async {
        if (previous?.hasValue == true || !next.hasValue) return;
        try {
          final photo = await ref.read(clothingPhotosProvider).recover();
          if (photo != null && context.mounted) {
            router.go('/add/review', extra: photo);
          }
        } catch (_) {
          if (context.mounted) router.go('/add?recovery=failed');
        }
      });
    }
    final themeId =
        ref.watch(stylePreferencesProvider).value?.themeId ?? 'terracotta';
    return MaterialApp.router(
      title: 'Vest AI',
      debugShowCheckedModeBanner: false,
      theme: wardrobeTheme(paletteId: themeId),
      // The prompt looks for an update once the app is on screen.
      builder: (context, child) => UpdatePrompt(
        navigatorKey: ref.watch(rootNavigatorKeyProvider),
        child: ref
            .watch(wardrobeSnapshotProvider)
            .when(
              data: (_) => child!,
              loading: () => const Scaffold(
                body: Center(
                  child: CircularProgressIndicator(
                    semanticsLabel: 'Opening wardrobe',
                  ),
                ),
              ),
              error: (_, _) => Scaffold(
                bottomNavigationBar:
                    ref.watch(cloudAccountProvider) != null ||
                        ref.watch(guestSignInProvider) != null
                    ? const SafeArea(child: AccountTile())
                    : null,
                body: SafeArea(
                  child: EmptyState(
                    title: 'Wardrobe unavailable',
                    message: 'Your wardrobe could not be opened. Check your connection and retry.',
                    actionLabel: 'Retry',
                    onAction: () {
                      ref.invalidate(databaseProvider);
                      ref.invalidate(localRepositoryProvider);
                    },
                  ),
                ),
              ),
            ),
      ),
      routerConfig: router,
    );
  }
}
