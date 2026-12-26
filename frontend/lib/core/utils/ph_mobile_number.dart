import 'package:flutter/services.dart';

/// Philippine mobile numbers: typed as the 10 digits after +63
/// ("917 123 4567") and saved as "+639171234567".
///
/// Mirrors backend/src/utils/ph-mobile-number.ts, which checks sign-ups and
/// profile updates the same way.
abstract final class PhMobileNumber {
  static const countryCode = '+63';

  /// Digits after the country code.
  static const length = 10;

  static final _notDigit = RegExp(r'\D');
  static final _valid = RegExp(r'^9\d{9}$');

  /// The digits after +63, however the number was written: "0917 123 4567",
  /// "+63 917 123 4567" and "9171234567" all give "9171234567".
  static String localDigits(String value) {
    var digits = value.replaceAll(_notDigit, '').replaceFirst(RegExp(r'^0+'), '');
    if (digits.startsWith('63') && (digits.length > length || value.trimLeft().startsWith(countryCode))) {
      digits = digits.substring(2);
    }
    return digits.replaceFirst(RegExp(r'^0+'), '');
  }

  static bool isValid(String value) => _valid.hasMatch(localDigits(value));

  /// How a valid number is saved.
  static String international(String value) => '$countryCode${localDigits(value)}';
}

/// Keeps a field to the digits after +63. The 0 or +63 a number is often
/// typed or pasted with is dropped, since the field already shows +63.
class PhMobileNumberFormatter extends TextInputFormatter {
  const PhMobileNumberFormatter();

  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    var digits = PhMobileNumber.localDigits(newValue.text);
    if (digits.length > PhMobileNumber.length) {
      // A digit typed into a full field changes nothing.
      if (oldValue.text.length == PhMobileNumber.length && oldValue.selection.isCollapsed) return oldValue;
      digits = digits.substring(0, PhMobileNumber.length);
    }
    if (digits == newValue.text) return newValue;
    // The cursor keeps the same digits after it.
    final cursor = newValue.selection.isValid ? newValue.selection.end : newValue.text.length;
    final digitsAfter = newValue.text.substring(cursor).replaceAll(RegExp(r'\D'), '').length;
    return TextEditingValue(
      text: digits,
      selection: TextSelection.collapsed(offset: (digits.length - digitsAfter).clamp(0, digits.length)),
    );
  }
}
