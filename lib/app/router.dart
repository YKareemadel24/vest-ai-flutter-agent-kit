import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/widgets.dart';
import '../features/auth/account_screen.dart';
import '../features/auth/cloud_account.dart';
import '../features/backup/presentation/wardrobe_backup_screen.dart';
import '../features/calendar/presentation/calendar_screen.dart';
import '../features/calendar/presentation/day_plan_screen.dart';
import '../features/favorites/presentation/favorites_screen.dart';
import '../features/home/presentation/home_screen.dart';
import '../features/intake/presentation/add_screen.dart';
import '../features/intake/presentation/review_screen.dart';
import '../features/outfits/presentation/outfit_details_screen.dart';
import '../features/outfits/presentation/outfit_builder_screen.dart';
import '../features/wardrobe/presentation/clothing_details_screen.dart';
import '../features/wardrobe/presentation/wardrobe_screen.dart';
import '../features/weather/style_settings.dart';
import '../features/weather/weather_settings.dart';
import '../features/onboarding/welcome_guide.dart';
import '../features/update/presentation/update_settings.dart';
import 'app_shell.dart';

/// The root navigator, so the update dialog can open above every route.
final rootNavigatorKeyProvider = Provider<GlobalKey<NavigatorState>>(
  (_) => GlobalKey<NavigatorState>(),
);

final routerProvider = Provider<GoRouter>((ref) {
  final router = GoRouter(
    navigatorKey: ref.watch(rootNavigatorKeyProvider),
    initialLocation: '/home',
    errorBuilder: (_, _) => const _UnavailableScreen(),
    routes: [
      GoRoute(path: '/', redirect: (_, _) => '/home'),
      StatefulShellRoute.indexedStack(
        builder: (_, state, shell) => WelcomeGuide(
          atHome: state.uri.path == '/home',
          child: AppShell(shell: shell),
        ),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(path: '/home', builder: (_, _) => const HomeScreen()),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/calendar',
                builder: (_, _) => const CalendarScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/wardrobe',
                builder: (_, _) => const WardrobeScreen(),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: '/add',
        builder: (_, state) => AddScreen(
          recoveryFailed: state.uri.queryParameters['recovery'] == 'failed',
        ),
        routes: [
          GoRoute(
            path: 'review',
            builder: (_, state) => ReviewScreen(
              sample: state.uri.queryParameters['source'] == 'sample',
              photo: state.extra is Uint8List ? state.extra as Uint8List : null,
            ),
          ),
        ],
      ),
      GoRoute(
        path: '/wardrobe/:id',
        builder: (_, state) =>
            ClothingDetailsScreen(id: state.pathParameters['id']!),
        routes: [
          GoRoute(
            path: 'edit',
            builder: (_, state) =>
                ReviewScreen(editId: state.pathParameters['id']),
          ),
        ],
      ),
      GoRoute(path: '/favorites', builder: (_, _) => const FavoritesScreen()),
      GoRoute(
        path: '/outfits/build',
        builder: (_, _) => const OutfitBuilderScreen(),
      ),
      GoRoute(
        path: '/calendar/day',
        builder: (_, state) {
          final raw = state.uri.queryParameters['date'];
          final date = raw == null ? null : DateTime.tryParse(raw);
          if (date == null || date.toIso8601String().split('T').first != raw) {
            return const _UnavailableScreen();
          }
          return DayPlanScreen(date: date);
        },
      ),
      GoRoute(
        path: '/outfits/:id',
        builder: (_, state) {
          final raw = state.uri.queryParameters['date'];
          final parsed = raw == null ? null : DateTime.tryParse(raw);
          final validDate =
              parsed != null && parsed.toIso8601String().split('T').first == raw
              ? parsed
              : null;
          return OutfitDetailsScreen(
            id: state.pathParameters['id']!,
            date: validDate,
          );
        },
        routes: [
          GoRoute(
            path: 'edit',
            builder: (_, state) =>
                OutfitBuilderScreen(id: state.pathParameters['id']),
          ),
        ],
      ),
      GoRoute(
        path: '/settings',
        builder: (context, _) => Scaffold(
          appBar: AppBar(title: const Text('Settings')),
          body: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 620),
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    const Card(child: AccountTile()),
                    const SizedBox(height: 12),
                    const ThemeSettingsCard(),
                    const SizedBox(height: 12),
                    Card(
                      child: ListTile(
                        leading: const Icon(Icons.lock_outline),
                        title: const Text('Wardrobe backup'),
                        subtitle: const Text(
                          'Create or restore an encrypted file.',
                        ),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => context.push('/settings/backup'),
                      ),
                    ),
                    const SizedBox(height: 12),
                    const Card(
                      child: Padding(
                        padding: EdgeInsets.all(12),
                        child: WeatherSettings(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    const Card(child: UpdateSettings()),
                  ],
                ),
              ),
            ),
          ),
        ),
        routes: [
          GoRoute(path: 'account', builder: (_, _) => const AccountScreen()),
          GoRoute(
            path: 'backup',
            builder: (_, _) => const WardrobeBackupScreen(),
          ),
        ],
      ),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});

class _UnavailableScreen extends StatelessWidget {
  const _UnavailableScreen();
  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: EmptyState(
        title: 'Page unavailable',
        message: 'Choose a day or an item from your wardrobe.',
        actionLabel: 'Go home',
        onAction: () => context.go('/home'),
      ),
    ),
  );
}
