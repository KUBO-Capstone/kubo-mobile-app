import 'package:flutter/material.dart';

import '../../core/constants/app_colors.dart';
import '../../core/utils/password_policy.dart';
import '../../l10n/l10n.dart';

/// The password rules under a new-password field, each ticked green the
/// moment what is typed meets it. Rebuilds with [controller].
class KuboPasswordChecklist extends StatelessWidget {
  const KuboPasswordChecklist({super.key, required this.controller, this.showErrors = false});

  final TextEditingController controller;

  /// After a submit attempt: unmet rules turn red instead of grey.
  final bool showErrors;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: controller,
      builder: (context, value, _) {
        return Semantics(
          container: true,
          label: tr('Password requirements'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final rule in PasswordPolicy.rules)
                _RuleLine(label: tr(rule.label, {'minLength': PasswordPolicy.minLength}), met: rule.isMetBy(value.text), showError: showErrors),
            ],
          ),
        );
      },
    );
  }
}

class _RuleLine extends StatelessWidget {
  const _RuleLine({required this.label, required this.met, required this.showError});

  final String label;
  final bool met;
  final bool showError;

  @override
  Widget build(BuildContext context) {
    final color = met
        ? AppColors.green
        : showError
            ? Colors.redAccent
            : AppColors.gray;
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      // Its own node, so a screen reader reads each rule and whether it is met.
      child: Semantics(
        container: true,
        label: '$label, ${met ? tr('done') : tr('not yet')}',
        excludeSemantics: true,
        child: Row(
          children: [
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 150),
              child: Icon(
                met ? Icons.check_circle : Icons.radio_button_unchecked,
                key: ValueKey(met),
                size: 16,
                color: color,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                label,
                style: TextStyle(color: color, fontSize: 12, fontWeight: met ? FontWeight.w600 : FontWeight.w400),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
