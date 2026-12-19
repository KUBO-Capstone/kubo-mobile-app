import 'dart:async';
import 'dart:convert';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../../core/constants/api_config.dart';
import '../../l10n/l10n.dart';
import 'api_request.dart';
import 'app_preferences.dart';
import 'crash_reports.dart';

/// What the app needs from Firebase Cloud Messaging; tests use a fake.
abstract class PushMessaging {
  /// This installation's address, or null when there is none to have.
  Future<String?> token();

  /// Fires when Firebase gives the installation a new address.
  Stream<void> get tokenChanges;

  Future<void> deleteToken();

  /// Whether the user lets Kubo show notifications.
  Future<bool> isAllowed();

  /// Shows the phone's own permission question.
  Future<void> ask();

  /// What each tapped notification was about, the one that opened the app
  /// included.
  Stream<Map<String, dynamic>> get taps;
}

/// Notifications while the app is closed. The server sends them to every
/// phone the account is signed in on, so this keeps the server's list
/// right: the phone is added on sign-in, and taken off on sign-out.
///
/// Does nothing until [start], which only gets past its first line in a
/// build with a Firebase project (see [KuboFirebase]).
abstract final class PushNotifications {
  static PushMessaging? _messaging;
  static StreamSubscription<void>? _tokenChanges;
  static http.Client _client = http.Client();

  static Future<void> start() async {
    if (!KuboFirebase.isReady) return;
    use(_FirebasePush());
    // Signed out while offline, so Firebase was never told: do it now.
    if (ApiSession.token == null && await AppPreferences.instance.read(AppPreferences.pushRegistered) == 'yes') {
      unawaited(signOut(null));
    }
  }

  @visibleForTesting
  static void use(PushMessaging? messaging, {http.Client? client}) {
    _messaging = messaging;
    if (client != null) _client = client;
    _tokenChanges?.cancel();
    _tokenChanges = messaging?.tokenChanges.listen((_) => sync());
  }

  /// What tapped notifications are about (see `NotificationTarget.fromPush`).
  static Stream<Map<String, dynamic>> get taps => _messaging?.taps ?? const Stream.empty();

  /// Asks once, ever, for permission to notify. Called when the app is
  /// first on screen for a signed-in user, not over the login page.
  static Future<void> askOnce() async {
    final messaging = _messaging;
    if (messaging == null || ApiSession.token == null) return;
    try {
      if (!await messaging.isAllowed() && await AppPreferences.instance.isUnset(AppPreferences.pushAsked)) {
        await AppPreferences.instance.write(AppPreferences.pushAsked, 'yes');
        await messaging.ask();
        await sync();
      }
    } catch (error) {
      debugPrint('Could not ask about notifications: $error');
    }
  }

  /// Tells the server to notify this phone for the signed-in account, in
  /// the app's language. Runs on every sign-in and session check, when the
  /// language changes, and when the password does, which makes the server
  /// forget every phone.
  static Future<void> sync() async {
    final messaging = _messaging;
    final session = ApiSession.token;
    if (messaging == null || session == null) return;
    try {
      if (!await messaging.isAllowed()) return;
      final token = await messaging.token();
      if (token == null || ApiSession.token != session) return;
      checkResponse(await _send('POST', session, {
        'token': token,
        'platform': defaultTargetPlatform == TargetPlatform.iOS ? 'ios' : 'android',
        'language': AppLanguageController.instance.value.code,
      }));
      await AppPreferences.instance.write(AppPreferences.pushRegistered, 'yes');
    } catch (error) {
      // Tried again on the next launch.
      debugPrint('Could not register for notifications: $error');
    }
  }

  /// Stops this phone's notifications for the account that just signed out
  /// of [session]. Giving up the address works even when the server cannot
  /// be told.
  static Future<void> signOut(String? session) async {
    final messaging = _messaging;
    if (messaging == null) return;
    try {
      if (session != null && await messaging.isAllowed()) {
        final token = await messaging.token();
        if (token != null) await _send('DELETE', session, {'token': token});
      }
    } catch (error) {
      debugPrint('Could not tell the server this phone signed out: $error');
    }
    // Someone signed in meanwhile: the address is theirs now.
    if (ApiSession.token != null) return;
    try {
      await messaging.deleteToken();
      await AppPreferences.instance.write(AppPreferences.pushRegistered, 'no');
    } catch (error) {
      debugPrint('Could not give up the notification address: $error');
    }
  }

  // With [session] spelled out: by the time a sign-out is sent, the app's
  // own session is already gone.
  static Future<http.Response> _send(String method, String session, Map<String, Object> body) async {
    final request = http.Request(method, Uri.parse('${ApiConfig.baseUrl}/notifications/devices'))
      ..headers.addAll({'Content-Type': 'application/json', 'Authorization': 'Bearer $session'})
      ..body = jsonEncode(body);
    return http.Response.fromStream(await _client.send(request).timeout(apiTimeout));
  }
}

// The token calls are marked deprecated in favour of installation ids, which
// the server would have to send to instead. Both still work.
// ignore_for_file: deprecated_member_use
class _FirebasePush implements PushMessaging {
  final FirebaseMessaging _messaging = FirebaseMessaging.instance;

  @override
  Future<String?> token() => _messaging.getToken();

  @override
  Stream<void> get tokenChanges => _messaging.onTokenRefresh;

  @override
  Future<void> deleteToken() => _messaging.deleteToken();

  @override
  Future<bool> isAllowed() async {
    final status = (await _messaging.getNotificationSettings()).authorizationStatus;
    return status == AuthorizationStatus.authorized || status == AuthorizationStatus.provisional;
  }

  @override
  Future<void> ask() => _messaging.requestPermission();

  @override
  Stream<Map<String, dynamic>> get taps async* {
    final opened = await _messaging.getInitialMessage();
    if (opened != null) yield opened.data;
    yield* FirebaseMessaging.onMessageOpenedApp.map((message) => message.data);
  }
}
