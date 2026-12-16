import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';

/// The app's Firebase project: crash reports here, push notifications in
/// `push_notifications.dart`. Off wherever it is not set up (no
/// `google-services.json` in the build, the web, a desktop), and the app
/// runs the same without it. Setup: docs/firebase.md.
abstract final class KuboFirebase {
  static bool _ready = false;

  /// Whether this build has a Firebase project to talk to.
  static bool get isReady => _ready;

  static Future<void> start() async {
    if (kIsWeb || !(defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS)) return;
    try {
      // Reads google-services.json, built into the app. Never holds up the
      // first frame for long.
      await Firebase.initializeApp().timeout(const Duration(seconds: 5));
      _ready = true;
    } catch (error) {
      debugPrint('Firebase is off in this build (docs/firebase.md): $error');
    }
  }
}

/// Sends crashes and uncaught errors to Firebase Crashlytics, so the team
/// hears about them without someone having to say. Release and profile
/// builds only. Reports never name the user.
abstract final class CrashReports {
  static Future<void> start() async {
    if (!KuboFirebase.isReady) return;
    try {
      final crashlytics = FirebaseCrashlytics.instance;
      await crashlytics.setCrashlyticsCollectionEnabled(!kDebugMode);

      final showError = FlutterError.onError;
      FlutterError.onError = (details) {
        showError?.call(details);
        if (isWorthReporting(details)) crashlytics.recordFlutterError(details);
      };
      PlatformDispatcher.instance.onError = (error, stack) {
        crashlytics.recordError(error, stack, fatal: true);
        return true;
      };

      // Checks the whole path once; see docs/firebase.md.
      if (const bool.fromEnvironment('KUBO_TEST_CRASH')) {
        Timer(const Duration(seconds: 5), crashlytics.crash);
      }
    } catch (error) {
      debugPrint('Crash reports are off: $error');
    }
  }

  /// A photo that did not load over a weak connection is an error to
  /// Flutter, and would bury the real ones.
  @visibleForTesting
  static bool isWorthReporting(FlutterErrorDetails details) =>
      !details.silent && details.library != 'image resource service';
}
