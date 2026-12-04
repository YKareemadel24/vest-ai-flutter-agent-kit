import 'dart:convert';

import 'package:ai_wardrobe_app/features/auth/cloud_account.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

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
  testWidgets('account form handles missing input and a rejected sign-in', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(500, 1200);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(home: SignInScreen(client: api)));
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
}
