import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/l10n/l10n.dart';
import 'package:frontend/shared/data/app_preferences.dart';

// Flutter runs this around every test file. Each test starts in English on a
// phone whose owner has already seen the guide, so it does not open over the
// screen under test; a test about the guide sets its own preferences.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  setUp(() {
    AppPreferences.instance = _GuideSeen();
    AppLanguageController.instance.value = AppLanguage.english;
  });
  await testMain();
}

class _GuideSeen extends MemoryPreferences {
  @override
  Future<bool> isUnset(String key) async => !key.startsWith('kubo.guide_seen.') && await super.isUnset(key);
}
