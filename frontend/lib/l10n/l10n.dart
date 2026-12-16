import 'package:flutter/widgets.dart';

import '../shared/data/app_preferences.dart';
import 'fil.dart';

/// The languages the app can be shown in.
enum AppLanguage {
  english('en', 'English', Locale('en', 'US')),
  filipino('fil', 'Filipino', Locale('fil', 'PH'));

  const AppLanguage(this.code, this.label, this.locale);

  /// What is saved on the device and sent to the server.
  final String code;

  /// The language's own name for itself, never translated.
  final String label;

  /// For Flutter's own texts: the date picker, copy and paste.
  final Locale locale;

  static AppLanguage fromCode(String? code) =>
      values.firstWhere((language) => language.code == code, orElse: () => english);
}

/// The language in use. [choose] changes it for the whole app at once (see
/// `KuboApp`) and keeps the choice on this device.
class AppLanguageController extends ValueNotifier<AppLanguage> {
  AppLanguageController._() : super(AppLanguage.english);

  static final AppLanguageController instance = AppLanguageController._();

  /// Takes the language chosen on an earlier launch; called by `main`.
  Future<void> restore() async {
    value = AppLanguage.fromCode(await AppPreferences.instance.read(AppPreferences.language));
  }

  void choose(AppLanguage language) {
    if (language == value) return;
    value = language;
    AppPreferences.instance.write(AppPreferences.language, language.code);
  }
}

bool get _isFilipino => AppLanguageController.instance.value == AppLanguage.filipino;

/// [english] in the app's language. The English text is the key, so a text
/// with no translation yet shows in English (`test/l10n_test.dart` lists
/// those). [args] fill the `{name}` placeholders:
///
/// ```dart
/// tr('Order #{id} placed.', {'id': order.id})
/// ```
///
/// Call it while building, never in a `const` or `static` value: it has to
/// run again when the language changes. Filipino lives in `fil.dart`.
String tr(String english, [Map<String, Object?> args = const <String, Object?>{}]) {
  final text = _isFilipino ? (filipino[english] ?? english) : english;
  if (args.isEmpty) return text;
  return text.replaceAllMapped(_placeholder, (match) {
    final name = match[1]!;
    return args.containsKey(name) ? '${args[name]}' : match[0]!;
  });
}

final RegExp _placeholder = RegExp(r'\{(\w+)\}');

/// An error the server answered with, in the app's language. It arrives with
/// its names and numbers already filled in, so it is matched against the
/// templates in `serverFilipino`; anything else is returned as it came.
String trServer(String message) => _match(message, serverFilipino, _serverTemplates);

/// The same for the lines the server writes into chats and notifications
/// ("Offered PHP 60/kg x 5 kg"), in `eventFilipino`. Kept to those lines, so
/// a message someone typed stays as they typed it.
String trEvent(String message) => _match(message, eventFilipino, _eventTemplates);

String _match(String message, Map<String, String> texts, List<_ServerTemplate> templates) {
  if (!_isFilipino || message.isEmpty) return message;
  final exact = texts[message];
  if (exact != null) return exact;
  for (final template in templates) {
    final match = template.pattern.firstMatch(message);
    if (match == null) continue;
    return template.filipino.replaceAllMapped(_placeholder, (placeholder) {
      final index = template.names.indexOf(placeholder[1]!);
      return index < 0 ? placeholder[0]! : _match(match[index + 1]!, texts, templates);
    });
  }
  return message;
}

class _ServerTemplate {
  _ServerTemplate(String english, this.filipino)
      : names = [for (final match in _placeholder.allMatches(english)) match[1]!],
        pattern = RegExp('^${english.splitMapJoin(
          _placeholder,
          onMatch: (_) => '(.+?)',
          onNonMatch: RegExp.escape,
        )}\$', dotAll: true);

  final String filipino;
  final List<String> names;
  final RegExp pattern;
}

List<_ServerTemplate> _templatesIn(Map<String, String> texts) => [
  for (final MapEntry(:key, :value) in texts.entries)
    if (key.contains('{')) _ServerTemplate(key, value),
];

final List<_ServerTemplate> _serverTemplates = _templatesIn(serverFilipino);
final List<_ServerTemplate> _eventTemplates = _templatesIn(eventFilipino);

/// Builds every widget under [root] again, keeping their state: typed text,
/// scroll positions and open pages all stay. The app calls it when the
/// language changes, since widgets read it through [tr] without listening.
void rebuildEverything(Element root) {
  void visit(Element element) {
    element.markNeedsBuild();
    element.visitChildren(visit);
  }

  root.visitChildren(visit);
}
