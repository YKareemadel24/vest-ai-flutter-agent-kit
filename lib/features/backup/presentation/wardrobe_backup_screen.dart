import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/local_wardrobe.dart';
import '../../../data/wardrobe_providers.dart';
import '../../auth/cloud_account.dart';
import '../data/wardrobe_backup.dart';

class WardrobeBackupScreen extends ConsumerStatefulWidget {
  const WardrobeBackupScreen({super.key});

  @override
  ConsumerState<WardrobeBackupScreen> createState() =>
      _WardrobeBackupScreenState();
}

class _WardrobeBackupScreenState extends ConsumerState<WardrobeBackupScreen> {
  bool _busy = false;

  void _message(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _run(
    Future<void> Function(WardrobeStorage) action, {
    required String failure,
  }) async {
    setState(() => _busy = true);
    try {
      await action(await ref.read(localRepositoryProvider.future));
    } on WardrobeProblem catch (error) {
      _message(error.message);
    } on FormatException catch (error) {
      _message(error.message);
    } catch (_) {
      _message(failure);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<String?> _askPassword({required bool creating}) => showDialog<String>(
    context: context,
    builder: (_) => _BackupPasswordDialog(creating: creating),
  );

  Future<void> _save(WardrobeStorage repository) async {
    if (!mounted) return;
    final password = await _askPassword(creating: true);
    if (password == null || !mounted) return;
    final data = await repository.readBackup();
    final file = await compute(encryptWardrobeBackup, (data, password));
    if (!mounted) return;
    final date = localDay(DateTime.now());
    final saved = await FilePicker.saveFile(
      fileName: 'vest-ai-$date.vestbackup',
      bytes: file,
      dialogTitle: 'Save encrypted wardrobe',
    );
    if (saved != null) {
      _message('Encrypted backup saved.');
    } else if (kIsWeb) {
      _message('Check your browser downloads for the encrypted backup.');
    }
  }

  Future<void> _restore(WardrobeStorage repository) async {
    if (!mounted) return;
    final selected = await FilePicker.pickFile(
      dialogTitle: 'Open an encrypted wardrobe backup',
    );
    if (selected == null || !mounted) return;
    final length = await selected.length();
    if (length != null && length > maxWardrobeBackupBytes) {
      throw const FormatException('This backup exceeds 36 MB.');
    }
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in selected.readAsByteStream()) {
      if (bytes.length + chunk.length > maxWardrobeBackupBytes) {
        throw const FormatException('This backup exceeds 36 MB.');
      }
      bytes.add(chunk);
    }
    if (!mounted) return;
    final password = await _askPassword(creating: false);
    if (password == null || !mounted) return;
    final data = await compute(decryptWardrobeBackup, (
      bytes.takeBytes(),
      password,
    ));
    if (!mounted) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Replace this wardrobe?'),
        content: Text(
          ref.read(cloudAccountProvider) != null
              ? 'Restoring replaces the garments, photos, outfits, plans, and wear history in your account on all devices.'
              : 'Restoring replaces garments, photos, outfits, plans, and wear '
                    'history on this device with the contents of the backup.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('Replace wardrobe'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await repository.restoreBackup(data);
    _message('Wardrobe restored.');
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Wardrobe backup')),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 540),
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              const Text(
                'Save a password-protected copy of your garments, photos, '
                'outfits, calendar plans, and wear history. Keep the password '
                'to restore the file on this device or another device.',
              ),
              const SizedBox(height: 24),
              FilledButton.icon(
                onPressed: _busy
                    ? null
                    : () => _run(
                        _save,
                        failure: 'Unable to save the encrypted backup.',
                      ),
                icon: const Icon(Icons.download_outlined),
                label: const Text('Create backup'),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: _busy
                    ? null
                    : () => _run(
                        _restore,
                        failure: 'Unable to restore this backup.',
                      ),
                icon: const Icon(Icons.upload_file_outlined),
                label: const Text('Restore backup'),
              ),
              if (_busy)
                const Padding(
                  padding: EdgeInsets.only(top: 16),
                  child: LinearProgressIndicator(
                    semanticsLabel: 'Working on wardrobe backup',
                  ),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _BackupPasswordDialog extends StatefulWidget {
  const _BackupPasswordDialog({required this.creating});

  final bool creating;

  @override
  State<_BackupPasswordDialog> createState() => _BackupPasswordDialogState();
}

class _BackupPasswordDialogState extends State<_BackupPasswordDialog> {
  final _form = GlobalKey<FormState>();
  final _password = TextEditingController();

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.creating ? 'Create backup password' : 'Backup password'),
    content: Form(
      key: _form,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              autofocus: true,
              controller: _password,
              obscureText: true,
              enableSuggestions: false,
              autocorrect: false,
              maxLength: 128,
              decoration: const InputDecoration(labelText: 'Password'),
              validator: (value) {
                if (widget.creating && (value?.trim().length ?? 0) < 12) {
                  return 'Use at least 12 characters.';
                }
                if (value == null || value.isEmpty) return 'Enter a password.';
                return null;
              },
            ),
            if (widget.creating)
              TextFormField(
                obscureText: true,
                enableSuggestions: false,
                autocorrect: false,
                maxLength: 128,
                decoration: const InputDecoration(
                  labelText: 'Confirm password',
                ),
                validator: (value) => value == _password.text
                    ? null
                    : 'The passwords must match.',
              ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: () {
          if (_form.currentState!.validate()) {
            Navigator.pop(context, _password.text);
          }
        },
        child: const Text('Continue'),
      ),
    ],
  );
}
