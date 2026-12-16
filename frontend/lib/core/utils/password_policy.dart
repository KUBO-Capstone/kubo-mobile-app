import '../../l10n/l10n.dart';

/// What a new password must have. The sign-up and Change Password forms tick
/// these off as the password is typed, and refuse to submit until every one
/// is met. The server checks the same list (backend/src/utils/
/// password-policy.ts), so keep the two in step.
abstract final class PasswordPolicy {
  static const minLength = 8;
  static const maxLength = 128;

  static final List<PasswordRule> rules = [
    PasswordRule('At least {minLength} characters', (p) => p.runes.length >= minLength),
    PasswordRule('An uppercase letter (A-Z)', (p) => RegExp(r'\p{Lu}', unicode: true).hasMatch(p)),
    PasswordRule('A lowercase letter (a-z)', (p) => RegExp(r'\p{Ll}', unicode: true).hasMatch(p)),
    PasswordRule('A number (0-9)', (p) => RegExp(r'\p{N}', unicode: true).hasMatch(p)),
    // Anything that is not a letter, a digit or a space.
    PasswordRule('A special character (e.g. ! @ # \$)', (p) => RegExp(r'[^\p{L}\p{N}\s]', unicode: true).hasMatch(p)),
  ];

  static bool isStrong(String password) =>
      password.runes.length <= maxLength && rules.every((rule) => rule.isMetBy(password));

  /// What to show under the field when Save or Create Account is tapped with
  /// a password that is not there yet, or null when it is fine.
  static String? error(String password) {
    if (password.isEmpty) return tr('Choose a password.');
    if (password.runes.length > maxLength) return tr('Use at most {maxLength} characters.', {'maxLength': maxLength});
    if (!isStrong(password)) return tr('Your password needs everything ticked below.');
    return null;
  }
}

class PasswordRule {
  const PasswordRule(this.label, this._test);

  /// English; shown through `tr`, with `{minLength}` filled in.
  final String label;
  final bool Function(String password) _test;

  bool isMetBy(String password) => _test(password);
}
