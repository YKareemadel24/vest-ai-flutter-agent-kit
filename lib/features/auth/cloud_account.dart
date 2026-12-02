import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/theme.dart';
import '../../data/cloud_wardrobe.dart';
import '../../data/wardrobe_providers.dart';
import '../weather/preference_store.dart';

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

class CloudSessionGate extends StatelessWidget {
  const CloudSessionGate({
    super.key,
    required this.client,
    required this.child,
  });
  final SupabaseClient client;
  final Widget child;
  @override
  Widget build(BuildContext context) => StreamBuilder<AuthState>(
    stream: client.auth.onAuthStateChange,
    builder: (_, state) {
      final user = client.auth.currentUser;
      if (user == null) return MaterialApp(home: SignInScreen(client: client));
      return _AccountScope(
        key: ValueKey(user.id),
        client: client,
        owner: user.id,
        child: child,
      );
    },
  );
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
      return const ListTile(
        leading: Icon(Icons.inventory_2_outlined),
        title: Text('Local wardrobe'),
        subtitle: Text(
          'Garments, outfits, plans, and wear history are stored on this device.',
        ),
      );
    }
    return ListTile(
      leading: const Icon(Icons.account_circle_outlined),
      title: Text(client.auth.currentUser?.email ?? 'Wardrobe account'),
      subtitle: const Text('Private account wardrobe'),
      trailing: TextButton(
        onPressed: () async {
          try {
            await client.auth.signOut(scope: SignOutScope.local);
          } catch (_) {
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Could not sign out. Try again.')),
              );
            }
          }
        },
        child: const Text('Sign out'),
      ),
    );
  }
}

class SignInScreen extends StatefulWidget {
  const SignInScreen({super.key, required this.client});
  final SupabaseClient client;
  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen> {
  // Must match the deep link registered in AndroidManifest.xml / Info.plist
  // and be allow-listed under Supabase Auth → URL Configuration → Redirect
  // URLs, otherwise confirmation emails still point at the project's default
  // Site URL (e.g. http://localhost:3000).
  static const _loginRedirectUrl = 'aiwardrobe://login-callback';

  final email = TextEditingController(), password = TextEditingController();
  bool busy = false, create = false, obscurePassword = true;
  String? error, info;
  String? pendingConfirmationEmail;

  @override
  void dispose() {
    email.dispose();
    password.dispose();
    super.dispose();
  }

  /// Confirmation links must land back in the app so the session is captured
  /// on device instead of opening a dead browser page.
  String get emailRedirectTo =>
      kIsWeb ? Uri.base.toString() : _loginRedirectUrl;

  String describeAuthError(AuthException e) {
    switch (e.code) {
      case 'invalid_credentials':
        return 'Email or password is incorrect.';
      case 'email_not_confirmed':
        return 'Confirm your email first — tap the link we sent, then sign in.';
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

  Future<void> submit() async {
    final address = email.text.trim();
    if (address.isEmpty || password.text.isEmpty) {
      setState(() {
        error = 'Enter your email and password.';
        info = null;
      });
      return;
    }
    setState(() {
      busy = true;
      error = null;
      info = null;
    });
    try {
      if (create) {
        final response = await widget.client.auth.signUp(
          email: address,
          password: password.text,
          emailRedirectTo: emailRedirectTo,
        );
        if (mounted && response.session == null) {
          setState(() {
            pendingConfirmationEmail = address;
            info = 'Check $address for a confirmation link, then sign in here.';
          });
        }
      } else {
        await widget.client.auth.signInWithPassword(
          email: address,
          password: password.text,
        );
      }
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

  Future<void> resendConfirmation() async {
    final address = pendingConfirmationEmail;
    if (address == null) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await widget.client.auth.resend(
        type: OtpType.signup,
        email: address,
        emailRedirectTo: emailRedirectTo,
      );
      if (mounted) {
        setState(() => info = 'Confirmation email sent again to $address.');
      }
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('AI Wardrobe')),
      body: SafeArea(
        child: AutofillGroup(
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              Semantics(
                header: true,
                child: Text(
                  create ? 'Create your account' : 'Welcome back',
                  style: theme.textTheme.headlineSmall,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                create
                    ? 'Save garments, plan outfits and get daily suggestions across your devices.'
                    : 'Sign in to reach the wardrobe saved in this account.',
                style: theme.textTheme.bodySmall,
              ),
              const SizedBox(height: 24),
              TextField(
                controller: email,
                keyboardType: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.email],
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                  labelText: 'Email',
                  prefixIcon: Icon(Icons.alternate_email_outlined),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: password,
                obscureText: obscurePassword,
                autofillHints: [
                  create ? AutofillHints.newPassword : AutofillHints.password,
                ],
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => submit(),
                decoration: InputDecoration(
                  labelText: create ? 'Password (8+ characters)' : 'Password',
                  prefixIcon: const Icon(Icons.lock_outline),
                  suffixIcon: IconButton(
                    onPressed: () =>
                        setState(() => obscurePassword = !obscurePassword),
                    icon: Icon(
                      obscurePassword
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                    ),
                    tooltip: obscurePassword
                        ? 'Show password'
                        : 'Hide password',
                  ),
                ),
              ),
              if (error != null) ...[
                const SizedBox(height: 16),
                _MessageBanner.error(message: error!),
              ],
              if (info != null) ...[
                const SizedBox(height: 16),
                _MessageBanner.info(
                  message: info!,
                  actionLabel: pendingConfirmationEmail == null
                      ? null
                      : 'Resend email',
                  onAction: busy ? null : resendConfirmation,
                ),
              ],
              const SizedBox(height: 20),
              FilledButton(
                onPressed: busy ? null : submit,
                child: busy
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.4,
                          semanticsLabel: 'Working',
                        ),
                      )
                    : Text(create ? 'Create account' : 'Sign in'),
              ),
              TextButton(
                onPressed: busy
                    ? null
                    : () => setState(() {
                        create = !create;
                        error = null;
                        info = null;
                      }),
                child: Text(
                  create ? 'Use existing account' : 'Create an account',
                ),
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
      icon = Icons.error_outline,
      actionLabel = null,
      onAction = null;

  const _MessageBanner.info({
    required this.message,
    this.actionLabel,
    this.onAction,
  }) : background = AppColors.primarySoft,
       foreground = AppColors.inkWarm,
       icon = Icons.mark_email_unread_outlined;

  final String message;
  final Color? background;
  final Color? foreground;
  final IconData icon;
  final String? actionLabel;
  final VoidCallback? onAction;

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
            if (actionLabel != null)
              TextButton(onPressed: onAction, child: Text(actionLabel!)),
          ],
        ),
      ),
    );
  }
}
