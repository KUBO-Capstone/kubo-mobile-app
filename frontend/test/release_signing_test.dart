import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

// Android installs an update only over an app signed with the same key, so a
// release signed with a computer's debug key would strand everyone who has
// Kubo. The build itself refuses to run without the key; this keeps the
// setting from being changed back. See docs/app_updates.md.
void main() {
  final gradle = File('android/app/build.gradle.kts').readAsStringSync().replaceAll('\r\n', '\n');

  test('releases are signed with the Kubo key, never the debug key', () {
    final release = RegExp(r'\n    buildTypes \{\n        release \{\n(.*?)\n        \}', dotAll: true).firstMatch(gradle)?.group(1);
    expect(release, contains('signingConfig = signingConfigs.findByName("release")'));
    expect(gradle, isNot(contains('getByName("debug")')));
    expect(gradle, contains('throw GradleException("Cannot sign a release of Kubo'));
  });

  test('the key and its passwords stay out of git', () {
    final ignored = File('android/.gitignore').readAsLinesSync().map((line) => line.trim());
    expect(ignored, containsAll(['key.properties', '**/*.keystore', '**/*.jks']));
  });
}
