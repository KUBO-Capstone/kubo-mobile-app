import 'package:flutter/material.dart';

import 'app.dart';
import 'features/login/services/auth_service.dart';
import 'l10n/l10n.dart';
import 'shared/data/crash_reports.dart';
import 'shared/data/push_notifications.dart';

// Application entry point. The session saved by the last launch is read
// before the first frame, so someone who was signed in opens straight into
// the app instead of seeing the login screen flash by, and so is the
// language. Crash reports start first, to catch anything after them.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await KuboFirebase.start();
  await CrashReports.start();
  await Future.wait([AuthService.restoreSession(), AppLanguageController.instance.restore()]);
  await PushNotifications.start();
  runApp(const KuboApp());
}
