import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../data/local_wardrobe.dart';
import '../../data/wardrobe_providers.dart';
import 'account_deletion.dart';
import 'account_sync.dart';
import 'cloud_account.dart';
import 'sync_description.dart';

final accountEmailProvider = Provider<String?>(
  (ref) => ref.watch(cloudAccountProvider)?.auth.currentUser?.email,
);

class AccountScreen extends ConsumerStatefulWidget {
  const AccountScreen({super.key});

  @override
  ConsumerState<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends ConsumerState<AccountScreen> {
  late final AppLifecycleListener lifecycle;
  bool syncing = false;
  bool deleting = false;
  bool deleted = false;
  String? syncError;
  String? deleteError;

  @override
  void initState() {
    super.initState();
    lifecycle = AppLifecycleListener(onResume: _syncQuietly);
    WidgetsBinding.instance.addPostFrameCallback((_) => _syncQuietly());
  }

  @override
  void dispose() {
    lifecycle.dispose();
    super.dispose();
  }

  Future<void> _syncQuietly() async {
    if (!mounted || syncing || deleting) return;
    setState(() {
      syncing = true;
      syncError = null;
    });
    try {
      await ref.read(accountSyncProvider)();
    } on WardrobeProblem catch (e) {
      if (mounted) setState(() => syncError = e.message);
    } catch (_) {
      if (mounted) {
        setState(
          () => syncError = 'Could not refresh the account. Check your connection and try again.',
        );
      }
    } finally {
      if (mounted) setState(() => syncing = false);
    }
  }

  Future<void> _signOut() async {
    final client = ref.read(cloudAccountProvider);
    if (client == null || deleting) return;
    try {
      await client.auth.signOut(scope: SignOutScope.local);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not sign out. Try again.')),
        );
      }
    }
  }

  Future<void> _confirmDelete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        final scheme = Theme.of(dialogContext).colorScheme;
        return AlertDialog(
          title: const Text('Delete account?'),
          content: const SingleChildScrollView(
            child: Text(
              'This permanently deletes your account and every garment, outfit, '
              'plan, wear record, and uploaded photo in it on all devices. '
              'This cannot be undone.',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              key: const Key('confirm-delete-account'),
              style: FilledButton.styleFrom(
                backgroundColor: scheme.error,
                foregroundColor: scheme.onError,
              ),
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Delete account'),
            ),
          ],
        );
      },
    );
    if (confirmed != true || !mounted) return;
    setState(() {
      deleting = true;
      deleteError = null;
    });
    try {
      await ref.read(accountDeletionProvider).deleteAccount();
      if (mounted) setState(() => deleted = true);
    } on AccountProblem catch (e) {
      if (mounted) setState(() => deleteError = e.message);
    } catch (_) {
      if (mounted) {
        setState(
          () => deleteError = 'Could not delete your account. Check your connection and try again.',
        );
      }
    } finally {
      if (mounted) setState(() => deleting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (deleted) {
      return Scaffold(
        appBar: AppBar(title: const Text('Account')),
        body: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.check_circle_outline,
                    size: 44,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  const SizedBox(height: 12),
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      'Account deleted.',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Your wardrobe and photos were removed and you were signed out.',
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final scheme = Theme.of(context).colorScheme;
    final email = ref.watch(accountEmailProvider) ?? 'Wardrobe account';
    final status = ref.watch(syncStatusProvider).value;
    final busy = syncing || deleting;
    final syncingNow = syncing || (status?.isSyncing ?? false);
    final description = syncingNow
        ? 'Syncing…'
        : status == null
        ? 'Checking sync…'
        : syncDescription(status);
    final icon = syncingNow
        ? Icons.sync
        : status?.failed == true
        ? Icons.cloud_off_outlined
        : Icons.cloud_done_outlined;

    return Scaffold(
      appBar: AppBar(title: const Text('Account')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            ListTile(
              leading: const Icon(Icons.account_circle_outlined),
              title: Text(email),
              subtitle: const Text('Private account wardrobe'),
            ),
            const Divider(),
            ListTile(
              leading: Icon(icon),
              title: Text(syncingNow ? 'Syncing wardrobe' : 'Wardrobe sync'),
              subtitle: Semantics(liveRegion: true, child: Text(description)),
              trailing: syncingNow
                  ? const SizedBox.square(
                      dimension: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.4,
                        semanticsLabel: 'Syncing wardrobe',
                      ),
                    )
                  : TextButton(
                      key: const Key('sync-now'),
                      onPressed: busy ? null : _syncQuietly,
                      child: const Text('Sync now'),
                    ),
            ),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16),
              child: Text(
                'Changes save to your account immediately. Sync now to load '
                'changes made on another device.',
              ),
            ),
            if (syncError case final message?) ...[
              const SizedBox(height: 12),
              _ProblemBanner(
                message: message,
                onRetry: busy ? null : _syncQuietly,
              ),
            ],
            const Divider(),
            ListTile(
              leading: const Icon(Icons.logout),
              title: const Text('Sign out'),
              subtitle: const Text(
                'This device stops showing the account wardrobe.',
              ),
              onTap: busy ? null : _signOut,
            ),
            const Divider(),
            ListTile(
              key: const Key('delete-account-action'),
              enabled: !busy,
              leading: Icon(Icons.delete_forever_outlined, color: scheme.error),
              title: Text(
                'Delete account',
                style: TextStyle(color: scheme.error),
              ),
              subtitle: const Text(
                'Permanently removes the account, wardrobe, and photos.',
              ),
              onTap: busy ? null : _confirmDelete,
            ),
            if (deleting) ...[
              const SizedBox(height: 8),
              const LinearProgressIndicator(semanticsLabel: 'Deleting account'),
            ],
            if (deleteError case final message?) ...[
              const SizedBox(height: 12),
              _ProblemBanner(
                message: message,
                onRetry: busy ? null : _confirmDelete,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ProblemBanner extends StatelessWidget {
  const _ProblemBanner({required this.message, required this.onRetry});
  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: scheme.errorContainer,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            Icon(Icons.error_outline, size: 20, color: scheme.onErrorContainer),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: TextStyle(color: scheme.onErrorContainer, fontSize: 13),
              ),
            ),
            TextButton(onPressed: onRetry, child: const Text('Retry')),
          ],
        ),
      ),
    );
  }
}
