import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/utils/password_policy.dart';
import '../../../l10n/l10n.dart';
import '../../../shared/widgets/kubo_page_app_bar.dart';
import '../../../shared/widgets/kubo_password_checklist.dart';
import '../../../shared/widgets/kubo_password_field.dart';
import '../../shell/screens/app_shell.dart';
import '../services/auth_service.dart';

/// Forgot password, in two steps on one page: the email to send a code to,
/// then the code with a new password, which signs straight in.
class ForgotPasswordPage extends StatefulWidget {
  const ForgotPasswordPage({super.key, this.email = '', this.service});

  /// What was already typed on the login page.
  final String email;

  /// Tests pass one with a fake client.
  final AuthService? service;

  @override
  State<ForgotPasswordPage> createState() => _ForgotPasswordPageState();
}

class _ForgotPasswordPageState extends State<ForgotPasswordPage> {
  late final TextEditingController _email = TextEditingController(text: widget.email);
  final _code = TextEditingController();
  final _password = TextEditingController();
  final _confirmation = TextEditingController();
  late final AuthService _service = widget.service ?? AuthService();

  /// Where the code went; null until one was asked for.
  String? _sentTo;
  bool _busy = false;

  /// Set by the button; before that no field complains.
  bool _submitted = false;

  @override
  void initState() {
    super.initState();
    for (final controller in [_code, _password, _confirmation]) {
      controller.addListener(() => setState(() {}));
    }
  }

  @override
  void dispose() {
    for (final controller in [_email, _code, _password, _confirmation]) {
      controller.dispose();
    }
    _service.dispose();
    super.dispose();
  }

  String? get _codeError =>
      _submitted && !RegExp(r'^\d{6}$').hasMatch(_code.text.trim()) ? tr('Enter the 6-digit code from the email.') : null;

  String? get _passwordError => _submitted ? PasswordPolicy.error(_password.text) : null;

  String? get _confirmationError {
    final text = _confirmation.text;
    if (text.isEmpty) return _submitted ? tr('Type the new password again.') : null;
    if (text != _password.text && (_submitted || text.length >= _password.text.length)) {
      return tr('Does not match the new password.');
    }
    return null;
  }

  Future<void> _sendCode() async {
    final email = _email.text.trim();
    if (!email.contains('@')) {
      _message(tr('Enter the email of your Kubo account'));
      return;
    }
    await _run(() async {
      await _service.requestPasswordReset(email);
      if (!mounted) return;
      final again = _sentTo != null;
      setState(() {
        _sentTo = email;
        _submitted = false;
        _code.clear();
      });
      if (again) _message(tr('A new code is on its way. The old one no longer works.'));
    });
  }

  Future<void> _resetPassword() async {
    setState(() => _submitted = true);
    if (_codeError != null || _passwordError != null || _confirmationError != null) return;
    await _run(() async {
      await _service.resetPassword(email: _sentTo!, code: _code.text.trim(), newPassword: _password.text);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('Password updated successfully.'))));
      Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(AppShell.route(), (_) => false);
    });
  }

  Future<void> _run(Future<void> Function() work) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await work();
    } on SignInSuperseded {
      // Another sign-in finished first and has already opened the app.
    } catch (error) {
      if (mounted) _message(error.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _message(String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) {
    final sentTo = _sentTo;
    return Scaffold(
      appBar: KuboPageAppBar(title: tr('Forgot Password')),
      body: AutofillGroup(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: sentTo == null ? _emailStep() : _codeStep(sentTo),
        ),
      ),
    );
  }

  List<Widget> _emailStep() => [
        Text(
          tr('Enter the email of your Kubo account. We will send you a code to set a new password.'),
          style: const TextStyle(color: AppColors.black, fontSize: 14, height: 1.45),
        ),
        const SizedBox(height: 20),
        TextField(
          controller: _email,
          keyboardType: TextInputType.emailAddress,
          textInputAction: TextInputAction.done,
          autofillHints: const [AutofillHints.email],
          onSubmitted: (_) => _sendCode(),
          decoration: InputDecoration(labelText: tr('Email')),
        ),
        const SizedBox(height: 24),
        _button(tr('Send Code'), _sendCode),
      ];

  List<Widget> _codeStep(String sentTo) => [
        // "If": the server does not say whether the email has an account.
        Text(
          tr('If {email} has a Kubo account, a 6-digit code is on its way. Check your Spam folder too. The code works for 15 minutes.', {'email': sentTo}),
          style: const TextStyle(color: AppColors.black, fontSize: 14, height: 1.45),
        ),
        const SizedBox(height: 20),
        TextField(
          controller: _code,
          keyboardType: TextInputType.number,
          textInputAction: TextInputAction.next,
          autofillHints: const [AutofillHints.oneTimeCode],
          inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700, letterSpacing: 6),
          decoration: InputDecoration(labelText: tr('6-Digit Code'), errorText: _codeError),
        ),
        const SizedBox(height: 16),
        KuboPasswordField(
          controller: _password,
          textInputAction: TextInputAction.next,
          autofillHints: const [AutofillHints.newPassword],
          decoration: InputDecoration(labelText: tr('New Password'), errorText: _passwordError),
        ),
        const SizedBox(height: 10),
        KuboPasswordChecklist(controller: _password, showErrors: _submitted),
        const SizedBox(height: 16),
        KuboPasswordField(
          controller: _confirmation,
          textInputAction: TextInputAction.done,
          autofillHints: const [AutofillHints.newPassword],
          onSubmitted: (_) => _resetPassword(),
          decoration: InputDecoration(labelText: tr('Confirm New Password'), errorText: _confirmationError),
        ),
        const SizedBox(height: 24),
        _button(tr('Set New Password'), _resetPassword),
        const SizedBox(height: 8),
        TextButton(onPressed: _busy ? null : _sendCode, child: Text(tr('Send a New Code'))),
        TextButton(
          onPressed: _busy ? null : () => setState(() => _sentTo = null),
          child: Text(tr('Use a Different Email')),
        ),
      ];

  Widget _button(String label, VoidCallback onPressed) => ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 50),
        child: FilledButton(
          onPressed: _busy ? null : onPressed,
          child: _busy
              ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2))
              : Text(label, textAlign: TextAlign.center),
        ),
      );
}
