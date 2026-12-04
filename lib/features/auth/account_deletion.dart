import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AccountProblem implements Exception {
  const AccountProblem(this.message);
  final String message;
}

abstract interface class AccountDeletion {
  /// Deletes the signed-in account and its remote wardrobe, then clears the
  /// local session. Throws [AccountProblem] with user-facing text on failure.
  Future<void> deleteAccount();
}

class SupabaseAccountDeletion implements AccountDeletion {
  SupabaseAccountDeletion(this.client);
  final SupabaseClient client;

  @override
  Future<void> deleteAccount() async {
    try {
      await client.functions.invoke('delete-account');
    } on FunctionsHttpException catch (e) {
      throw AccountProblem(switch (e.status) {
        401 =>
          'Your session expired. Sign in again before deleting your account.',
        404 => 'Account deletion is not deployed for this build.',
        _ => 'Could not delete your account. Try again.',
      });
    } on FunctionException {
      throw const AccountProblem(
        'Account deletion is temporarily unavailable. Try again later.',
      );
    } catch (_) {
      throw const AccountProblem(
        'Could not reach the account service. Check your connection and try again.',
      );
    }
    try {
      await client.auth.signOut(scope: SignOutScope.local);
    } catch (_) {
      throw const AccountProblem(
        'Your account was deleted, but this device could not finish signing out. Restart the app.',
      );
    }
  }
}

class UnavailableAccountDeletion implements AccountDeletion {
  const UnavailableAccountDeletion();

  @override
  Future<void> deleteAccount() async =>
      throw const AccountProblem('Sign in to an account to delete it.');
}

final accountDeletionProvider = Provider<AccountDeletion>(
  (ref) => const UnavailableAccountDeletion(),
);
