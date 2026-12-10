/// How names and the short profile fields are saved and shown, so they look
/// the same on the profile, listings, chat and orders.
///
/// A value typed all in lower case ("juan dela cruz") or all in capitals
/// ("JUAN DELA CRUZ") becomes title case ("Juan Dela Cruz"). A value that
/// already mixes cases ("McArthur", "Maria dela Cruz") is the person's own
/// spelling and is kept. Runs of spaces collapse to one.
///
/// Mirrors backend/src/utils/text-format.ts, which applies the same rule
/// when saving; a word is a run of letters and digits, as in Postgres
/// initcap(), so "o'brien" becomes "O'Brien".
String normalizeNameCase(String value) {
  final trimmed = value.trim().replaceAll(RegExp(r'\s+'), ' ');
  if (!_letter.hasMatch(trimmed)) return trimmed;
  final singleCase = trimmed == trimmed.toLowerCase() || trimmed == trimmed.toUpperCase();
  return singleCase ? titleCase(trimmed) : trimmed;
}

/// Upper-cases the first letter or digit of every word and lower-cases the
/// rest. A combining mark (an accent typed as its own character) stays with
/// the letter before it. Emails and passwords must never go through this.
String titleCase(String value) {
  final buffer = StringBuffer();
  var startOfWord = true;
  for (final rune in value.runes) {
    final character = String.fromCharCode(rune);
    if (_combiningMark.hasMatch(character)) {
      buffer.write(character);
    } else if (_wordCharacter.hasMatch(character)) {
      buffer.write(startOfWord ? character.toUpperCase() : character.toLowerCase());
      startOfWord = false;
    } else {
      buffer.write(character);
      startOfWord = true;
    }
  }
  return buffer.toString();
}

final _letter = RegExp(r'\p{L}', unicode: true);
final _wordCharacter = RegExp(r'[\p{L}\p{N}]', unicode: true);
final _combiningMark = RegExp(r'\p{M}', unicode: true);
