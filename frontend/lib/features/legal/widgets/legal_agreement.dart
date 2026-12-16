import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../l10n/l10n.dart';
import '../screens/legal_document_page.dart';
import '../services/legal_service.dart';

/// "I am 18 or older and agree to the Terms of Service and Privacy Policy",
/// with both names opening the document. Starts unticked: consent has to be
/// an action the person takes, never a default. The server refuses to create
/// an account without it and records the agreement.
class LegalAgreementCheckbox extends StatefulWidget {
  const LegalAgreementCheckbox({
    super.key,
    required this.value,
    required this.onChanged,
    this.errorText,
  });

  final bool value;
  final ValueChanged<bool> onChanged;

  /// Shown under the box in red, e.g. after a submit without ticking it.
  final String? errorText;

  @override
  State<LegalAgreementCheckbox> createState() => _LegalAgreementCheckboxState();
}

class _LegalAgreementCheckboxState extends State<LegalAgreementCheckbox> {
  late final TapGestureRecognizer _terms = TapGestureRecognizer()
    ..onTap = () => LegalDocumentPage.open(context, LegalDoc.terms);
  late final TapGestureRecognizer _privacy = TapGestureRecognizer()
    ..onTap = () => LegalDocumentPage.open(context, LegalDoc.privacy);

  @override
  void dispose() {
    _terms.dispose();
    _privacy.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const link = TextStyle(color: AppColors.green, fontWeight: FontWeight.w700, decoration: TextDecoration.underline);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Checkbox(
              key: const Key('legal-agreement-checkbox'),
              value: widget.value,
              activeColor: AppColors.green,
              isError: widget.errorText != null,
              onChanged: (value) => widget.onChanged(value ?? false),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(top: 12),
                child: GestureDetector(
                  // Tapping the sentence ticks the box too; the two names
                  // open their documents instead.
                  onTap: () => widget.onChanged(!widget.value),
                  child: Text.rich(
                    TextSpan(
                      style: const TextStyle(color: AppColors.black, fontSize: 13, height: 1.4),
                      children: [
                        TextSpan(text: tr('I am 18 or older and I agree to the ')),
                        TextSpan(text: tr('Terms of Service'), style: link, recognizer: _terms),
                        TextSpan(text: tr(' and the ')),
                        TextSpan(text: tr('Privacy Policy'), style: link, recognizer: _privacy),
                        TextSpan(text: tr(', including how Kubo uses my information.')),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
        if (widget.errorText != null)
          Padding(
            padding: const EdgeInsets.only(left: 48, top: 2),
            child: Text(widget.errorText!, style: TextStyle(color: Colors.red.shade700, fontSize: 12)),
          ),
      ],
    );
  }
}

/// Asked when a first Google sign-in would create a new Kubo account.
/// Resolves to whether the person agreed; dismissing the sheet is a no.
Future<bool> askToAcceptTermsForNewAccount(BuildContext context) async {
  final agreed = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => const _NewAccountTermsSheet(),
  );
  return agreed == true;
}

class _NewAccountTermsSheet extends StatefulWidget {
  const _NewAccountTermsSheet();

  @override
  State<_NewAccountTermsSheet> createState() => _NewAccountTermsSheetState();
}

class _NewAccountTermsSheetState extends State<_NewAccountTermsSheet> {
  bool _agreed = false;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(tr('Create your Kubo account'), style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            Text(
              tr('There is no Kubo account for this Google account yet. Kubo will use your Google name and email to create one.'),
              style: TextStyle(color: AppColors.gray, fontSize: 13, height: 1.4),
            ),
            const SizedBox(height: 8),
            LegalAgreementCheckbox(value: _agreed, onChanged: (value) => setState(() => _agreed = value)),
            const SizedBox(height: 12),
            ElevatedButton(
              key: const Key('legal-agreement-continue'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.green,
                foregroundColor: AppColors.white,
                minimumSize: const Size.fromHeight(50),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              onPressed: _agreed ? () => Navigator.of(context).pop(true) : null,
              child: Text(tr('Create Account'), style: TextStyle(fontWeight: FontWeight.w700)),
            ),
            TextButton(onPressed: () => Navigator.of(context).pop(false), child: Text(tr('Cancel'))),
          ],
        ),
      ),
    );
  }
}
