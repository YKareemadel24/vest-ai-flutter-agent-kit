import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:sembast/sembast.dart' show Database;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/theme.dart';
import 'studio_minimal_login.dart';
import '../../data/cloud_wardrobe.dart';
import '../../data/wardrobe_providers.dart';
import '../../data/wardrobe_sync.dart';
import '../weather/preference_store.dart';
import 'account_deletion.dart';
import 'sync_description.dart';

final cloudAccountProvider = Provider<SupabaseClient?>((_) => null);

class CloudPreferenceStore implements PreferenceStore {
  CloudPreferenceStore(this.client, this.owner);
  final SupabaseClient client;
  final String owner;
  final _events = <String, ValueNotifier<int>>{};
  bool _closed = false;
  void dispose() {
    _closed = true;
    for (final e in _events.values) {
      e.dispose();
    }
  }

  @override
  Stream<Map<String, dynamic>?> watch(String key) => Stream.multi((events) {
    final signal = _events.putIfAbsent(key, () => ValueNotifier(0));
    var request = 0;
    Future<void> load() async {
      final token = ++request;
      try {
        final row = await client
            .from('user_preferences')
            .select('value')
            .eq('user_id', owner)
            .eq('key', key)
            .maybeSingle();
        if (!_closed && token == request) {
          events.add(row?['value'] as Map<String, dynamic>?);
        }
      } catch (e, st) {
        if (!_closed && token == request) events.addError(e, st);
      }
    }

    signal.addListener(load);
    load();
    events.onCancel = () {
      request++;
      signal.removeListener(load);
    };
  });
  @override
  Future<void> refresh() async {
    if (_closed) return;
    for (final signal in _events.values) {
      signal.value++;
    }
  }

  @override
  Future<void> write(String key, Map<String, dynamic>? value) async {
    if (value == null) {
      await client
          .from('user_preferences')
          .delete()
          .eq('user_id', owner)
          .eq('key', key);
    } else {
      await client.from('user_preferences').upsert({
        'user_id': owner,
        'key': key,
        'value': value,
      });
    }
    if (!_closed) _events[key]?.value++;
  }
}

class CloudSessionGate extends StatefulWidget {
  const CloudSessionGate({
    super.key,
    required this.client,
    required this.child,
    this.openGuestDatabase = openWardrobeDatabase,
  });
  final Future<Database> Function(Ref, String) openGuestDatabase;
  final SupabaseClient client;
  final Widget child;
  @override
  State<CloudSessionGate> createState() => _CloudSessionGateState();
}

final guestSignInProvider = Provider<VoidCallback?>((_) => null);

class _CloudSessionGateState extends State<CloudSessionGate> {
  bool guest = false;
  late final StreamSubscription<AuthState> subscription;
  String? recoveryOwner;
  String? linkError;

  @override
  void initState() {
    super.initState();
    subscription = widget.client.auth.onAuthStateChange.listen(
      (state) {
        setState(() {
          final owner = state.session?.user.id;
          if (owner != null) guest = false;
          if (state.event == AuthChangeEvent.passwordRecovery) {
            recoveryOwner = owner;
          } else if (recoveryOwner != owner ||
              state.event == AuthChangeEvent.signedOut) {
            recoveryOwner = null;
          }
          linkError = null;
        });
      },
      onError: (Object error) {
        setState(
          () => linkError = 'This account link could not be opened. Try signing in or request a fresh link.',
        );
      },
    );
  }

  @override
  void dispose() {
    subscription.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final client = widget.client;
    final user = client.auth.currentUser;
    if (user == null && guest && linkError == null) {
      return ProviderScope(
        key: const ValueKey('local-guest'),
        overrides: [
          databaseProvider.overrideWith(
            (ref) => widget.openGuestDatabase(ref, 'vest_guest'),
          ),
          guestSignInProvider.overrideWithValue(
            () => setState(() => guest = false),
          ),
        ],
        child: widget.child,
      );
    }
    if (user == null || recoveryOwner == user.id) {
      return MaterialApp(
        debugShowCheckedModeBanner: false,
        home: SignInScreen(
          key: ValueKey(recoveryOwner),
          client: client,
          linkError: linkError,
          onGuest: user == null
              ? () => setState(() {
                  linkError = null;
                  guest = true;
                })
              : null,
          onRecovered: recoveryOwner == null
              ? null
              : () => setState(() => recoveryOwner = null),
        ),
      );
    }
    return _AccountScope(
      key: ValueKey(user.id),
      client: client,
      owner: user.id,
      child: widget.child,
    );
  }
}

// Recreate the entire Riverpod graph on identity changes so routes, pending
// garment drafts, cached photos and preferences cannot cross accounts.
class _AccountScope extends StatefulWidget {
  const _AccountScope({
    super.key,
    required this.client,
    required this.owner,
    required this.child,
  });
  final SupabaseClient client;
  final String owner;
  final Widget child;
  @override
  State<_AccountScope> createState() => _AccountScopeState();
}

class _AccountScopeState extends State<_AccountScope> {
  late final scope = ProviderContainer(
    overrides: [
      cloudAccountProvider.overrideWithValue(widget.client),
      databaseProvider.overrideWith(
        (ref) => openWardrobeDatabase(ref, 'forecast_${widget.owner}'),
      ),
      localRepositoryProvider.overrideWith((ref) async {
        final repo = CloudWardrobe(
          SupabaseWardrobeGateway(widget.client, widget.owner),
        );
        ref.onDispose(repo.dispose);
        await repo.initialize(DateTime.now());
        return repo;
      }),
      preferenceStoreProvider.overrideWith((ref) async {
        final store = CloudPreferenceStore(widget.client, widget.owner);
        ref.onDispose(store.dispose);
        return store;
      }),
      accountDeletionProvider.overrideWithValue(
        SupabaseAccountDeletion(widget.client),
      ),
    ],
  );
  @override
  void dispose() {
    scope.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      UncontrolledProviderScope(container: scope, child: widget.child);
}

class AccountTile extends ConsumerWidget {
  const AccountTile({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final client = ref.watch(cloudAccountProvider);
    if (client == null) {
      final signIn = ref.watch(guestSignInProvider);
      if (signIn != null) {
        return ListTile(
          title: const Text('Guest wardrobe · Sign in'),
          subtitle: const Text(
            'Guest items stay on this device. Sign in to open your separate cloud wardrobe.',
          ),
          onTap: signIn,
        );
      }
      return const ListTile(
        leading: Icon(Icons.inventory_2_outlined),
        title: Text('Local wardrobe'),
        subtitle: Text(
          'Garments, outfits, plans, and wear history are stored on this device.',
        ),
      );
    }
    final status = ref.watch(syncStatusProvider).value;
    return ListTile(
      leading: const Icon(Icons.account_circle_outlined),
      title: Text(client.auth.currentUser?.email ?? 'Wardrobe account'),
      subtitle: Text(syncDescription(status ?? const SyncStatus.idle(null))),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => context.push('/settings/account'),
    );
  }
}

enum _AccountForm { login, signup, requestReset, newPassword }

class SignInScreen extends StatefulWidget {
  const SignInScreen({
    super.key,
    required this.client,
    this.onGuest,
    this.onRecovered,
    this.linkError,
  });
  final SupabaseClient client;
  final VoidCallback? onGuest;
  final VoidCallback? onRecovered;
  final String? linkError;
  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen> {
  late final AppLifecycleListener lifecycle;
  final email = TextEditingController(), password = TextEditingController();
  late var form = widget.onRecovered == null
      ? _AccountForm.login
      : _AccountForm.newPassword;
  bool busy = false, obscurePassword = true;
  String? error, info, pendingConfirmationEmail;

  @override
  void initState() {
    super.initState();
    lifecycle = AppLifecycleListener(onResume: checkConfirmation);
  }

  Future<void> checkConfirmation() async {
    final address = pendingConfirmationEmail;
    if (address == null || widget.client.auth.currentSession != null) return;
    await run(() async {
      await widget.client.auth.signInWithPassword(
        email: address,
        password: password.text,
      );
    });
  }

  @override
  void dispose() {
    lifecycle.dispose();
    email.dispose();
    password.dispose();
    super.dispose();
  }

  String get emailRedirectTo => kIsWeb
      ? Uri.base.resolve(Uri.base.path).toString()
      : 'aiwardrobe://login-callback';

  void showForm(_AccountForm next) {
    setState(() {
      form = next;
      password.clear();
      obscurePassword = true;
      error = info = pendingConfirmationEmail = null;
    });
  }

  String describeAuthError(AuthException e) {
    switch (e.code) {
      case 'invalid_credentials':
        return 'Email or password is incorrect.';
      case 'email_not_confirmed':
        return 'Your email still needs confirmation. Open the latest confirmation link and try again.';
      case 'user_already_exists':
      case 'email_exists':
        return 'An account with this email already exists. Try signing in.';
      case 'over_email_send_rate_limit':
      case 'over_request_rate_limit':
        return 'Too many attempts. Wait a minute and try again.';
      case 'weak_password':
        return e.message;
      default:
        return e.message.isEmpty
            ? 'Something went wrong. Try again.'
            : e.message;
    }
  }

  Future<void> run(Future<void> Function() action) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = info = null;
    });
    try {
      await action();
    } on AuthException catch (e) {
      if (mounted) setState(() => error = describeAuthError(e));
    } catch (_) {
      if (mounted) {
        setState(
          () => error = 'Could not reach the account service. Try again.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> submit() => run(() async {
    final auth = widget.client.auth;
    final address = email.text.trim();
    if (form != _AccountForm.newPassword &&
        !RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(address)) {
      throw const AuthException('Enter a valid email address.');
    }
    if (form == _AccountForm.requestReset) {
      await auth.resetPasswordForEmail(address, redirectTo: emailRedirectTo);
      if (mounted) {
        setState(
          () => info =
              'If an account exists for $address, check your email. Open the reset link on this device.',
        );
      }
      return;
    }
    if (password.text.length < 8) {
      throw const AuthException('Use at least 8 characters for your password.');
    }
    if (form == _AccountForm.newPassword) {
      await auth.updateUser(UserAttributes(password: password.text));
      if (mounted) widget.onRecovered!();
      return;
    }
    final response = await auth.signUp(
      email: address,
      password: password.text,
      emailRedirectTo: emailRedirectTo,
    );
    if (mounted && response.session == null) {
      setState(() {
        pendingConfirmationEmail = address;
      });
    }
  });

  Future<void> resendConfirmation() => run(() async {
    final address = pendingConfirmationEmail!;
    await widget.client.auth.resend(
      type: OtpType.signup,
      email: address,
      emailRedirectTo: emailRedirectTo,
    );
    if (mounted) {
      setState(() => info = 'Another confirmation email was requested.');
    }
  });

  @override
  Widget build(BuildContext context) {
    if (form == _AccountForm.login) {
      return StudioMinimalLogin(
        onGuest: widget.onGuest,
        isSubmitting: busy,
        errorText: error ?? widget.linkError,
        onSignIn: (address, secret) => run(() async {
          try {
            await widget.client.auth.signInWithPassword(
              email: address,
              password: secret,
            );
          } on AuthException catch (e) {
            if (e.code != 'email_not_confirmed' || !mounted) rethrow;
            setState(() {
              form = _AccountForm.signup;
              pendingConfirmationEmail = address;
              password.text = secret;
            });
          }
        }),
        onGoogle: () => run(() async {
          final opened = await widget.client.auth.signInWithOAuth(
            OAuthProvider.google,
            redirectTo: emailRedirectTo,
            queryParams: const {'prompt': 'select_account'},
            // In-app browsers cannot follow a custom-scheme redirect, so the
            // Google consent page must open in the system browser.
            authScreenLaunchMode: kIsWeb
                ? LaunchMode.platformDefault
                : LaunchMode.externalApplication,
          );
          if (!opened) {
            throw const AuthException(
              'Could not open Google sign-in. Try again.',
            );
          }
        }),
        onForgotPassword: (address) {
          email.text = address;
          showForm(_AccountForm.requestReset);
        },
        onCreateAccount: () => showForm(_AccountForm.signup),
      );
    }
    final resetting = form == _AccountForm.requestReset;
    final updating = form == _AccountForm.newPassword;
    final confirming = pendingConfirmationEmail != null;
    final title = confirming
        ? 'Check your email'
        : resetting
        ? 'Reset your password'
        : updating
        ? 'Choose a new password'
        : 'Create your account';
    return Scaffold(
      backgroundColor: const Color(0xFFFFFBF6),
      appBar: AppBar(title: const Text('Vest AI')),
      body: SafeArea(
        child: AutofillGroup(
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              Semantics(
                header: true,
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
              ),
              const SizedBox(height: 24),
              if (confirming)
                Text(
                  'Open the confirmation link for $pendingConfirmationEmail, then return here. Check your spam or junk folder if it hasn’t arrived.',
                ),
              if (!updating && !confirming)
                TextField(
                  controller: email,
                  readOnly: busy,
                  keyboardType: TextInputType.emailAddress,
                  autofillHints: const [AutofillHints.email],
                  textInputAction: resetting
                      ? TextInputAction.done
                      : TextInputAction.next,
                  onSubmitted: resetting ? (_) => submit() : null,
                  decoration: const InputDecoration(labelText: 'Email'),
                ),
              if (!resetting && !confirming)
                TextField(
                  controller: password,
                  readOnly: busy,
                  obscureText: obscurePassword,
                  autofillHints: const [AutofillHints.newPassword],
                  onSubmitted: (_) => submit(),
                  decoration: InputDecoration(
                    labelText: 'Password (8+ characters)',
                    suffixIcon: IconButton(
                      onPressed: () =>
                          setState(() => obscurePassword = !obscurePassword),
                      tooltip: obscurePassword
                          ? 'Show password'
                          : 'Hide password',
                      icon: Icon(
                        obscurePassword
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                      ),
                    ),
                  ),
                ),
              if (error != null) ...[
                const SizedBox(height: 16),
                _MessageBanner.error(message: error!),
              ],
              if (info != null) ...[
                const SizedBox(height: 16),
                _MessageBanner.info(message: info!),
              ],
              const SizedBox(height: 20),
              FilledButton(
                onPressed: busy
                    ? null
                    : confirming
                    ? checkConfirmation
                    : submit,
                child: busy
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.4,
                          semanticsLabel: 'Working',
                        ),
                      )
                    : Text(
                        confirming
                            ? 'I confirmed my email'
                            : resetting
                            ? 'Send reset link'
                            : updating
                            ? 'Save new password'
                            : 'Create account',
                      ),
              ),
              if (confirming)
                OutlinedButton(
                  onPressed: busy ? null : resendConfirmation,
                  child: const Text('Resend email'),
                ),
              if (!updating)
                TextButton(
                  onPressed: busy ? null : () => showForm(_AccountForm.login),
                  child: const Text('Back to sign in'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MessageBanner extends StatelessWidget {
  const _MessageBanner.error({required this.message})
    : background = null,
      foreground = null,
      icon = Icons.error_outline;

  const _MessageBanner.info({required this.message})
    : background = AppColors.primarySoft,
      foreground = AppColors.inkWarm,
      icon = Icons.mark_email_unread_outlined;

  final String message;
  final Color? background;
  final Color? foreground;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final background = this.background ?? scheme.errorContainer;
    final foreground = this.foreground ?? scheme.onErrorContainer;
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            Icon(icon, size: 20, color: foreground),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: TextStyle(color: foreground, fontSize: 13),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
