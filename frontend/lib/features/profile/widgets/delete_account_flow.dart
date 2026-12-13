import 'package:flutter/material.dart';

import '../../../shared/data/profile_service.dart';
import '../../legal/screens/legal_document_page.dart';
import '../../legal/services/legal_service.dart';
import '../../login/services/auth_service.dart';
import '../../login/widgets/log_out_flow.dart';

/// Account Settings > Delete Account (and the updated-terms screen's way
/// out). Explains what goes and what stays, asks for the password again (or
/// the word DELETE for an account that signs in with Google only), then
/// deletes the account and returns to the login screen.
Future<void> confirmAndDeleteAccount(BuildContext context, {ProfileService? service}) async {
  final navigator = Navigator.of(context, rootNavigator: true);
  final messenger = ScaffoldMessenger.of(context);
  // A session saved before the server said whether the account has a
  // password does not know which confirmation to ask for: ask the server.
  if (AuthService.currentUser != null && AuthService.currentUser!['has_password'] is! bool) {
    await AuthService.refreshSession();
    if (!context.mounted) return;
  }
  final user = AuthService.currentUser;
  final userId = AuthService.currentUserId;
  if (user == null || userId == null) return;
  final hasPassword = user['has_password'];
  if (hasPassword is! bool) {
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('Could not check your account. Check your connection and try again.')));
    return;
  }
  final deleted = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _DeleteAccountDialog(userId: userId, hasPassword: hasPassword, service: service),
  );
  if (deleted != true || !navigator.mounted) return;
  endSessionAndShowLogin(navigator);
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(const SnackBar(content: Text('Your account has been deleted.')));
}

class _DeleteAccountDialog extends StatefulWidget {
  const _DeleteAccountDialog({required this.userId, required this.hasPassword, this.service});

  final int userId;
  final bool hasPassword;
  final ProfileService? service;

  @override
  State<_DeleteAccountDialog> createState() => _DeleteAccountDialogState();
}

class _DeleteAccountDialogState extends State<_DeleteAccountDialog> {
  late final ProfileService _service = widget.service ?? ProfileService();
  final _confirmation = TextEditingController();
  bool _deleting = false;
  String? _error;

  @override
  void dispose() {
    _confirmation.dispose();
    if (widget.service == null) _service.dispose();
    super.dispose();
  }

  bool get _ready => widget.hasPassword ? _confirmation.text.isNotEmpty : _confirmation.text.trim() == 'DELETE';

  Future<void> _delete() async {
    setState(() {
      _deleting = true;
      _error = null;
    });
    try {
      await _service.deleteAccount(
        widget.userId,
        password: widget.hasPassword ? _confirmation.text : null,
        typedConfirmation: widget.hasPassword ? null : _confirmation.text.trim(),
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (mounted) {
        setState(() {
          _deleting = false;
          _error = error.toString().replaceFirst('Exception: ', '');
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final red = Colors.red.shade700;
    // Back cannot close it while the deletion is under way.
    return PopScope(
      canPop: !_deleting,
      child: AlertDialog(
        title: const Text('Delete your account?'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'This cannot be undone. Your name, email, contact number, password, photo, addresses and '
                'followers are deleted, and your listings are taken down.\n\n'
                'Orders, reviews and the chat messages you sent stay for the other people involved, '
                'shown as "Deleted User".',
                style: TextStyle(fontSize: 13, height: 1.4),
              ),
              TextButton(
                style: TextButton.styleFrom(padding: EdgeInsets.zero),
                onPressed: _deleting ? null : () => LegalDocumentPage.open(context, LegalDoc.accountDeletion),
                child: const Text('What is deleted and what stays'),
              ),
              const SizedBox(height: 4),
              TextField(
                key: const Key('delete-account-confirmation'),
                controller: _confirmation,
                obscureText: widget.hasPassword,
                autofocus: true,
                enabled: !_deleting,
                decoration: InputDecoration(
                  labelText: widget.hasPassword ? 'Your password' : 'Type DELETE to confirm',
                  errorText: _error,
                  errorMaxLines: 3,
                ),
                onChanged: (_) => setState(() => _error = null),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: _deleting ? null : () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            key: const Key('delete-account-confirm'),
            onPressed: _deleting || !_ready ? null : _delete,
            style: TextButton.styleFrom(foregroundColor: red),
            child: _deleting
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : const Text('Delete Account'),
          ),
        ],
      ),
    );
  }
}
