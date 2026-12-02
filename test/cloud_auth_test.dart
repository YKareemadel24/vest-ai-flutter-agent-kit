import 'package:ai_wardrobe_app/features/auth/cloud_account.dart';
import 'package:flutter/material.dart';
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
    await tester.pumpWidget(MaterialApp(home: SignInScreen(client: api)));
    await tester.tap(find.text('Sign in'));
    await tester.pump();
    expect(find.text('Enter your email and password.'), findsOneWidget);
    expect(requests, 0);
    await tester.enterText(find.byType(TextField).first, 'person@example.test');
    await tester.enterText(find.byType(TextField).last, 'example password');
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();
    expect(requests, 1);
    expect(find.text('Email or password is incorrect.'), findsOneWidget);
    await tester.tap(find.text('Create an account'));
    await tester.pump();
    expect(find.text('Create account'), findsOneWidget);
  });

  testWidgets('sign-up redirects confirmation email into the app deep link', (
    tester,
  ) async {
    var signupUrl = '';
    var resent = 0;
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
    await tester.pumpWidget(MaterialApp(home: SignInScreen(client: client)));
    await tester.tap(find.text('Create an account'));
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
    expect(find.textContaining('sent again'), findsOneWidget);
  }, timeout: Timeout(const Duration(minutes: 2)));
}
