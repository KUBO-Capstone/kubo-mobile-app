import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../login/services/auth_service.dart';
import '../../login/widgets/log_out_flow.dart';
import '../../profile/widgets/delete_account_flow.dart';
import '../services/legal_service.dart';
import '../widgets/legal_agreement.dart';

/// Shown in place of the app when the signed-in account has not accepted
/// the current Terms of Service and Privacy Policy: accounts from before
/// they existed, and everyone after they change in a way that matters
/// (the server's `needs_legal_acceptance`). The only ways on are to accept
/// or to log out.
class LegalUpdatePage extends StatefulWidget {
  const LegalUpdatePage({super.key, this.service});

  /// Tests pass a fake; otherwise one is made and closed with the page.
  final LegalService? service;

  @override
  State<LegalUpdatePage> createState() => _LegalUpdatePageState();
}

class _LegalUpdatePageState extends State<LegalUpdatePage> {
  late final LegalService _service = widget.service ?? LegalService();
  bool _agreed = false;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    if (widget.service == null) _service.dispose();
    super.dispose();
  }

  Future<void> _accept() async {
    if (!_agreed) {
      setState(() => _error = 'Tick the box to continue, or log out.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await _service.accept(await _service.currentVersion());
      // The shell is listening, and shows the app instead of this page.
      AuthService.updateCurrentUser({'needs_legal_acceptance': false});
    } catch (error) {
      if (mounted) setState(() => _error = error.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      child: Scaffold(
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(24, 32, 24, 24),
            children: [
              const Icon(Icons.verified_user_outlined, color: AppColors.green, size: 48),
              const SizedBox(height: 16),
              const Text(
                'Our Terms and Privacy Policy',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: AppColors.black),
              ),
              const SizedBox(height: 10),
              const Text(
                'Before you continue, please read and accept Kubo\'s Terms of Service and Privacy Policy. '
                'They explain the rules for buying and selling on Kubo, what information we collect, '
                'who can see it, and the rights you have over it.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.gray, fontSize: 14, height: 1.45),
              ),
              const SizedBox(height: 20),
              LegalAgreementCheckbox(
                value: _agreed,
                errorText: _error,
                onChanged: (value) => setState(() {
                  _agreed = value;
                  _error = null;
                }),
              ),
              const SizedBox(height: 20),
              ElevatedButton(
                key: const Key('legal-update-accept'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.green,
                  foregroundColor: AppColors.white,
                  minimumSize: const Size.fromHeight(52),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: _saving ? null : _accept,
                child: _saving
                    ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.white))
                    : const Text('Accept and Continue', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: _saving ? null : () => endSessionAndShowLogin(Navigator.of(context, rootNavigator: true)),
                child: const Text('Log Out', style: TextStyle(color: AppColors.gray)),
              ),
              // Erasure is a right of its own (Data Privacy Act): nobody has
              // to accept new terms to be able to leave.
              TextButton(
                key: const Key('legal-update-delete'),
                onPressed: _saving ? null : () => confirmAndDeleteAccount(context),
                child: Text('Delete My Account Instead', style: TextStyle(color: Colors.red.shade700)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
