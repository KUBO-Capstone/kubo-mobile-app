import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/constants/app_colors.dart';
import '../../../l10n/l10n.dart';
import '../../../shared/widgets/kubo_page_app_bar.dart';
import '../../shell/screens/app_shell.dart';
import '../services/auth_service.dart';

/// The last step of signing up with an email: typing the code sent to it.
/// The account is only made with the right one. Back returns to the form,
/// still filled in, to fix the address.
class VerifyEmailPage extends StatefulWidget {
  const VerifyEmailPage({super.key, required this.email, required this.signUp});

  /// Where the code went.
  final String email;

  /// Sends the sign-up form again with this code. An empty one asks for a
  /// new code, which answers with [EmailCodeRequired].
  final Future<void> Function(String code) signUp;

  @override
  State<VerifyEmailPage> createState() => _VerifyEmailPageState();
}

class _VerifyEmailPageState extends State<VerifyEmailPage> {
  final _code = TextEditingController();
  bool _busy = false;

  /// Set by the button; before that the field does not complain.
  bool _submitted = false;

  @override
  void initState() {
    super.initState();
    _code.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  String? get _codeError =>
      _submitted && !RegExp(r'^\d{6}$').hasMatch(_code.text) ? tr('Enter the 6-digit code from the email.') : null;

  Future<void> _createAccount() async {
    setState(() => _submitted = true);
    if (_codeError != null) return;
    await _send(_code.text);
  }

  Future<void> _send(String code) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await widget.signUp(code);
      if (!mounted) return;
      // Nothing about codes stays on screen in the app.
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      // Replaces the whole sign-up flow, so Back cannot return to it.
      Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(AppShell.route(), (_) => false);
    } on EmailCodeRequired {
      if (!mounted) return;
      _submitted = false;
      _code.clear();
      _message(tr('A new code is on its way. The old one no longer works.'));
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
    return PopScope(
      // The account may be being made right now.
      canPop: !_busy,
      child: Scaffold(
        appBar: KuboPageAppBar(title: tr('Verify Your Email')),
        body: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text(
              tr('We sent a 6-digit code to {email}. It can take a minute to arrive. The code works for 15 minutes.', {'email': widget.email}),
              style: const TextStyle(color: AppColors.black, fontSize: 14, height: 1.45),
            ),
            const SizedBox(height: 10),
            Text(
              tr('No email yet? Check your Spam folder too.'),
              style: const TextStyle(color: AppColors.black, fontSize: 14, height: 1.45, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 20),
            TextField(
              controller: _code,
              autofocus: true,
              keyboardType: TextInputType.number,
              textInputAction: TextInputAction.done,
              autofillHints: const [AutofillHints.oneTimeCode],
              inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
              onSubmitted: (_) => _createAccount(),
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700, letterSpacing: 6),
              decoration: InputDecoration(labelText: tr('6-Digit Code'), errorText: _codeError),
            ),
            const SizedBox(height: 24),
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 50),
              child: FilledButton(
                onPressed: _busy ? null : _createAccount,
                child: _busy
                    ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2))
                    : Text(tr('Create Account'), textAlign: TextAlign.center),
              ),
            ),
            const SizedBox(height: 8),
            TextButton(onPressed: _busy ? null : () => _send(''), child: Text(tr('Send a New Code'))),
            TextButton(onPressed: _busy ? null : () => Navigator.of(context).pop(), child: Text(tr('Use a Different Email'))),
          ],
        ),
      ),
    );
  }
}
