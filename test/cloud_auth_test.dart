import 'dart:convert';

import 'package:ai_wardrobe_app/data/wardrobe_providers.dart';
import 'package:ai_wardrobe_app/data/wardrobe_sync.dart';
import 'package:ai_wardrobe_app/features/auth/account_deletion.dart';
import 'package:ai_wardrobe_app/features/auth/account_screen.dart';
import 'package:ai_wardrobe_app/features/auth/account_sync.dart';
import 'package:ai_wardrobe_app/features/auth/cloud_account.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:ai_wardrobe_app/main.dart';
import 'package:sembast/sembast_memory.dart';

/// In-memory PKCE storage: gotrue's default flow requires asyncStorage to
/// persist the code verifier between sign-up and the email confirmation.
class _MemoryPkceStorage extends GotrueAsyncStorage {
  final values = <String, String>{};
  @override
  Future<String?> getItem({required String key}) async => values[key];
  @override
  Future<void> setItem({required String key, required String value}) async {
    values[key] = value;
  }

  @override
  Future<void> removeItem({required String key}) async => values.remove(key);
}

void main() {
  var requests = 0;
  late SupabaseClient api;
  setUp(() {
    requests = 0;
    api = SupabaseClient(
      'https://wardrobe.invalid',
      'test-public-key',
      httpClient: MockClient((request) async {
        requests++;
        expect(request.url.path, '/auth/v1/token');
        return http.Response(
          '{"error_code":"invalid_credentials","message":"Invalid login credentials"}',
          400,
          headers: {'content-type': 'application/json'},
        );
      }),
      authOptions: AuthClientOptions(
        pkceAsyncStorage: _MemoryPkceStorage(),
        // flutter_test fails on timers left pending by gotrue's auto-refresh
        // ticker; tests provide no session to refresh anyway.
        autoRefreshToken: false,
      ),
    );
  });
  tearDown(() => api.dispose());
  testWidgets('guest opens starter outfit and can return to cloud login', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(500, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final factory = newDatabaseFactoryMemory();
    final gate = CloudSessionGate(
      client: api,
      openGuestDatabase: (ref, name) async {
        expect(name, 'vest_guest');
        final db = await factory.openDatabase(name);
        ref.onDispose(db.close);
        return db;
      },
      child: const WardrobeApp(),
    );
    await tester.pumpWidget(gate);
    await tester.pumpAndSettle();
    expect(find.text('Sign in'), findsOneWidget);
    expect(find.text('Continue with Google'), findsOneWidget);
    await tester.tap(find.text('Continue as guest'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Skip'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Suggest an outfit'));
    await tester.pumpAndSettle();
    expect(find.text('Suggested outfit'), findsOneWidget);
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Guest wardrobe · Sign in'));
    await tester.pumpAndSettle();
    expect(find.text('Sign in'), findsOneWidget);
    expect(find.text('Continue with Google'), findsOneWidget);
    expect(find.text('Continue as guest'), findsOneWidget);
    await tester.tap(find.text('Continue as guest'));
    await tester.pumpAndSettle();
    expect(find.text('Skip'), findsNothing);
    expect(find.byTooltip('Suggest an outfit'), findsOneWidget);
    expect(requests, 0);
  });

  testWidgets('a failed guest wardrobe can return to sign-in', (tester) async {
    await tester.pumpWidget(
      CloudSessionGate(
        client: api,
        openGuestDatabase: (_, _) async => throw StateError('Cannot open'),
        child: const WardrobeApp(),
      ),
    );
    final guest = find.text('Continue as guest');
    await tester.ensureVisible(guest);
    await tester.tap(guest);
    await tester.pumpAndSettle();

    expect(find.text('Wardrobe unavailable'), findsOneWidget);
    await tester.tap(find.text('Guest wardrobe · Sign in'));
    await tester.pumpAndSettle();
    expect(find.text('Continue with Google'), findsOneWidget);
    expect(guest, findsOneWidget);
  });

  testWidgets('account form handles missing input and a rejected sign-in', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(500, 1200);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(home: SignInScreen(client: api)));
    expect(find.text('Sample 23°C'), findsOneWidget);
    await tester.tap(find.text('Sign in'));
    await tester.pump();
    expect(find.text('Enter your email.'), findsOneWidget);
    expect(requests, 0);
    await tester.enterText(find.byType(TextField).first, 'person@example.test');
    await tester.enterText(find.byType(TextField).last, 'example password');
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();
    expect(requests, 1);
    expect(find.text('Email or password is incorrect.'), findsOneWidget);
    await tester.tap(find.text('Create account'));
    await tester.pump();
    expect(find.text('Create your account'), findsOneWidget);
  });

  testWidgets('Google action opens the Supabase Google authorization URL', (
    tester,
  ) async {
    const channel = MethodChannel('plugins.flutter.io/url_launcher');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    Uri? opened;
    messenger.setMockMethodCallHandler(channel, (call) async {
      opened = Uri.parse(call.arguments['url'] as String);
      return true;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await tester.pumpWidget(MaterialApp(home: SignInScreen(client: api)));
    final button = find.text('Continue with Google');
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(opened?.path, '/auth/v1/authorize');
    expect(opened?.queryParameters['provider'], 'google');
    expect(
      opened?.queryParameters['redirect_to'],
      'aiwardrobe://login-callback',
    );
    expect(opened?.queryParameters['code_challenge'], isNotEmpty);
  });

  testWidgets('reset email and recovered session lead to a password update', (
    tester,
  ) async {
    const user = {
      'id': 'account',
      'aud': 'authenticated',
      'app_metadata': {},
      'user_metadata': {},
    };
    final paths = <String>[];
    final client = SupabaseClient(
      'https://wardrobe.invalid',
      'public-key',
      authOptions: AuthClientOptions(
        pkceAsyncStorage: _MemoryPkceStorage(),
        autoRefreshToken: false,
      ),
      httpClient: MockClient((request) async {
        paths.add(request.url.path);
        Object result = {};
        switch (request.url.path) {
          case '/auth/v1/recover':
            expect(
              request.url.queryParameters['redirect_to'],
              'aiwardrobe://login-callback',
            );
            expect(jsonDecode(request.body)['email'], 'person@example.test');
          case '/auth/v1/verify':
            result = {
              'access_token': 'test',
              'refresh_token': 'refresh',
              'token_type': 'bearer',
              'expires_in': 3600,
              'user': user,
            };
          case '/auth/v1/user':
            expect(request.method, 'PUT');
            expect(jsonDecode(request.body)['password'], 'updated secret');
            result = user;
        }
        return http.Response(
          jsonEncode(result),
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    await tester.pumpWidget(
      CloudSessionGate(
        client: client,
        child: const MaterialApp(home: Text('Wardrobe open')),
      ),
    );
    await tester.enterText(find.byType(TextField).first, 'person@example.test');
    await tester.ensureVisible(find.text('Forgot password?'));
    await tester.tap(find.text('Forgot password?'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Send reset link'));
    await tester.pumpAndSettle();
    expect(find.textContaining('check your email'), findsOneWidget);
    await client.auth.verifyOTP(
      type: OtpType.recovery,
      tokenHash: 'test-recovery',
    );
    await tester.pumpAndSettle();
    expect(find.text('Choose a new password'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'updated secret');
    await tester.tap(find.text('Save new password'));
    await tester.pumpAndSettle();
    expect(paths, ['/auth/v1/recover', '/auth/v1/verify', '/auth/v1/user']);
    expect(find.text('Wardrobe open'), findsOneWidget);
  });

  testWidgets('sign-up redirects confirmation email into the app deep link', (
    tester,
  ) async {
    var signupUrl = '';
    var resent = 0;
    final checks = <Map<String, dynamic>>[];
    final client = SupabaseClient(
      'https://wardrobe.invalid',
      'test-public-key',
      httpClient: MockClient((request) async {
        if (request.url.path == '/auth/v1/signup') {
          signupUrl = request.url.toString();
          return http.Response(
            '{"id":"u1","aud":"authenticated","email":"person@example.test",'
            '"app_metadata":{},"user_metadata":{}}',
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.url.path == '/auth/v1/resend') {
          resent++;
          return http.Response(
            '{}',
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.url.path == '/auth/v1/token') {
          checks.add(jsonDecode(request.body) as Map<String, dynamic>);
          if (checks.length == 1) {
            return http.Response(
              '{"code":"email_not_confirmed","error_code":"email_not_confirmed","message":"Confirm email"}',
              400,
              headers: {'content-type': 'application/json'},
            );
          }
          return http.Response(
            '{"access_token":"test","refresh_token":"refresh","token_type":"bearer","expires_in":3600,"user":{"id":"u1","aud":"authenticated","app_metadata":{},"user_metadata":{}}}',
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('{}', 404);
      }),
      authOptions: AuthClientOptions(
        pkceAsyncStorage: _MemoryPkceStorage(),
        autoRefreshToken: false,
      ),
    );
    // No client.dispose() here: it awaits isolate teardown that can never
    // complete inside flutter_test's fake-async zone (hangs the test). The
    // mock client is discarded when the test process exits.
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(500, 1200);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(home: SignInScreen(client: client)));
    await tester.tap(find.text('Create account'));
    await tester.pump();
    await tester.enterText(find.byType(TextField).first, 'person@example.test');
    await tester.enterText(find.byType(TextField).last, 'example password');
    await tester.tap(find.text('Create account'));
    await tester.pumpAndSettle();
    expect(
      signupUrl,
      contains('redirect_to=aiwardrobe%3A%2F%2Flogin-callback'),
    );
    expect(find.textContaining('confirmation link'), findsOneWidget);
    await tester.tap(find.text('Resend email'));
    await tester.pumpAndSettle();
    expect(resent, 1);
    expect(find.textContaining('was requested'), findsOneWidget);
    await tester.tap(find.text('I confirmed my email'));
    await tester.pumpAndSettle();
    expect(find.textContaining('still needs confirmation'), findsOneWidget);
    expect(find.text('Resend email'), findsOneWidget);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(checks.length, 2);
    for (final body in checks) {
      expect(body['email'], 'person@example.test');
      expect(body['password'], 'example password');
    }
    expect(client.auth.currentUser?.id, 'u1');
  }, timeout: Timeout(const Duration(minutes: 2)));

  testWidgets('Google sign-in leaves the app for the system browser', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    try {
      const channel = MethodChannel('plugins.flutter.io/url_launcher');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      Map<Object?, Object?>? launch;
      messenger.setMockMethodCallHandler(channel, (call) async {
        launch = call.arguments as Map<Object?, Object?>;
        return true;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      await tester.pumpWidget(MaterialApp(home: SignInScreen(client: api)));
      final button = find.text('Continue with Google');
      await tester.ensureVisible(button);
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(launch?['useWebView'], isFalse);
      expect(launch?['useSafariVC'], isFalse);
      final url = Uri.parse(launch!['url'] as String);
      expect(url.queryParameters['prompt'], 'select_account');
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  test(
    'account deletion calls the function before clearing the session',
    () async {
      final requests = <String>[];
      final client = SupabaseClient(
        'https://wardrobe.invalid',
        'public-key',
        httpClient: MockClient((request) async {
          requests.add('${request.method} ${request.url.path}');
          if (request.url.path == '/functions/v1/delete-account') {
            return http.Response(
              'ok',
              200,
              headers: {'content-type': 'text/plain'},
            );
          }
          return http.Response('', 404);
        }),
        authOptions: AuthClientOptions(
          pkceAsyncStorage: _MemoryPkceStorage(),
          autoRefreshToken: false,
        ),
      );
      await SupabaseAccountDeletion(client).deleteAccount();
      expect(requests, ['POST /functions/v1/delete-account']);
    },
  );

  test('account deletion reports an undeployed function', () async {
    final client = SupabaseClient(
      'https://wardrobe.invalid',
      'public-key',
      httpClient: MockClient(
        (request) async => http.Response('not found', 404),
      ),
      authOptions: AuthClientOptions(
        pkceAsyncStorage: _MemoryPkceStorage(),
        autoRefreshToken: false,
      ),
    );
    await expectLater(
      SupabaseAccountDeletion(client).deleteAccount(),
      throwsA(
        isA<AccountProblem>().having(
          (problem) => problem.message,
          'message',
          contains('not deployed'),
        ),
      ),
    );
  });

  testWidgets('account screen syncs and confirms destructive deletion', (
    tester,
  ) async {
    var refreshes = 0;
    var deletions = 0;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          accountEmailProvider.overrideWithValue('person@example.test'),
          syncStatusProvider.overrideWith(
            (ref) => Stream.value(SyncStatus.idle(DateTime.now())),
          ),
          accountSyncProvider.overrideWithValue(() async {
            refreshes++;
          }),
          accountDeletionProvider.overrideWithValue(
            _FakeDeletion(() => deletions++),
          ),
        ],
        child: const MaterialApp(home: AccountScreen()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Synced just now'), findsOneWidget);
    expect(refreshes, 1);
    await tester.tap(find.byKey(const Key('sync-now')));
    await tester.pumpAndSettle();
    expect(refreshes, 2);

    await tester.tap(find.byKey(const Key('delete-account-action')));
    await tester.pumpAndSettle();
    expect(find.text('Delete account?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(deletions, 0);

    await tester.tap(find.byKey(const Key('delete-account-action')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('confirm-delete-account')));
    await tester.pumpAndSettle();
    expect(deletions, 1);
    expect(find.text('Account deleted.'), findsOneWidget);
  });

  testWidgets('account screen keeps the account when deletion fails', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          accountEmailProvider.overrideWithValue('person@example.test'),
          syncStatusProvider.overrideWith(
            (ref) => Stream.value(SyncStatus.idle(DateTime.now())),
          ),
          accountSyncProvider.overrideWithValue(() async {}),
          accountDeletionProvider.overrideWithValue(const _FailingDeletion()),
        ],
        child: const MaterialApp(home: AccountScreen()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('delete-account-action')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('confirm-delete-account')));
    await tester.pumpAndSettle();
    expect(find.textContaining('not deployed'), findsOneWidget);
    expect(find.text('Account deleted.'), findsNothing);
    expect(find.text('person@example.test'), findsOneWidget);
  });
}

class _FailingDeletion implements AccountDeletion {
  const _FailingDeletion();

  @override
  Future<void> deleteAccount() async => throw const AccountProblem(
    'Account deletion is not deployed for this build.',
  );
}

class _FakeDeletion implements AccountDeletion {
  _FakeDeletion(this.onDelete);
  final VoidCallback onDelete;

  @override
  Future<void> deleteAccount() async => onDelete();
}
