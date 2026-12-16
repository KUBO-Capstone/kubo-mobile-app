import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/features/notification/providers/notification_provider.dart';
import 'package:frontend/l10n/l10n.dart';
import 'package:frontend/shared/data/api_request.dart';
import 'package:frontend/shared/data/app_preferences.dart';
import 'package:frontend/shared/data/crash_reports.dart';
import 'package:frontend/shared/data/push_notifications.dart';

import 'support/fake_api.dart';

class _FakeMessaging implements PushMessaging {
  _FakeMessaging({this.allowed = false, this.says = true});

  bool allowed;

  /// What the user answers when asked.
  final bool says;
  int asked = 0;
  String? address = 'phone-1';
  final changes = StreamController<void>.broadcast();

  @override
  Future<String?> token() async => address;
  @override
  Stream<void> get tokenChanges => changes.stream;
  @override
  Future<void> deleteToken() async => address = null;
  @override
  Future<bool> isAllowed() async => allowed;
  @override
  Future<void> ask() async {
    asked++;
    allowed = says;
  }

  @override
  Stream<Map<String, dynamic>> get taps => const Stream.empty();
}

void main() {
  late FakeApi api;
  late MemoryPreferences preferences;

  _FakeMessaging use(_FakeMessaging messaging) {
    PushNotifications.use(messaging, client: api.client);
    return messaging;
  }

  setUp(() {
    api = FakeApi({
      'POST /notifications/devices': (_) => null,
      'DELETE /notifications/devices': (_) => null,
    });
    preferences = MemoryPreferences();
    AppPreferences.instance = preferences;
    ApiSession.token = 'session-a';
  });
  tearDown(() {
    PushNotifications.use(null);
    ApiSession.token = null;
  });

  test('a yes puts this phone on the account, in the app\'s language', () async {
    AppLanguageController.instance.value = AppLanguage.filipino;
    use(_FakeMessaging());
    await PushNotifications.askOnce();
    expect(api.requests.single.method, 'POST');
    expect(api.requests.single.headers['Authorization'], 'Bearer session-a');
    expect(jsonDecode(api.requests.single.body), {'token': 'phone-1', 'platform': 'android', 'language': 'fil'});
  });

  test('a no is not asked again, and nothing is sent', () async {
    final messaging = use(_FakeMessaging(says: false));
    await PushNotifications.askOnce();
    await PushNotifications.askOnce();
    expect(messaging.asked, 1);
    expect(api.requests, isEmpty);
  });

  test('does nothing without Firebase or a session', () async {
    PushNotifications.use(null);
    await PushNotifications.askOnce();
    await PushNotifications.sync();
    ApiSession.token = null;
    final messaging = use(_FakeMessaging(allowed: true));
    await PushNotifications.askOnce();
    await PushNotifications.sync();
    expect(messaging.asked, 0);
    expect(api.requests, isEmpty);
  });

  test('a new address reaches the server', () async {
    final messaging = use(_FakeMessaging(allowed: true))..address = 'phone-2';
    messaging.changes.add(null);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(jsonDecode(api.requests.single.body)['token'], 'phone-2');
  });

  test('signing out takes the phone off the account and gives up the address', () async {
    final messaging = use(_FakeMessaging(allowed: true));
    await PushNotifications.sync();
    ApiSession.token = null;
    await PushNotifications.signOut('session-a');
    expect(api.requests.last.method, 'DELETE');
    expect(api.requests.last.headers['Authorization'], 'Bearer session-a');
    expect(messaging.address, isNull);
    expect(preferences.values[AppPreferences.pushRegistered], 'no');
  });

  test('signing out offline still gives up the address', () async {
    api.routes['DELETE /notifications/devices'] = (_) => throw Exception('offline');
    final messaging = use(_FakeMessaging(allowed: true));
    ApiSession.token = null;
    await PushNotifications.signOut('session-a');
    expect(messaging.address, isNull);
  });

  test('someone signing in meanwhile keeps the address', () async {
    final messaging = use(_FakeMessaging(allowed: true));
    ApiSession.token = 'session-b';
    await PushNotifications.signOut('session-a');
    expect(messaging.address, 'phone-1');
  });

  test('a tapped notification opens what it is about; its values arrive as text', () {
    final order = NotificationTarget.fromPush({'type': 'order', 'order_id': '12'});
    expect(order?.type, NotificationTargetType.order);
    expect(order?.orderId, 12);
    final chat = NotificationTarget.fromPush({'type': 'message', 'conversation_id': '4'});
    expect(chat?.conversationId, 4);
    expect(NotificationTarget.fromPush({'something': 'else'}), isNull);
  });

  test('a photo that did not load is not a crash report', () {
    expect(CrashReports.isWorthReporting(const FlutterErrorDetails(exception: 'x', library: 'image resource service')), isFalse);
    expect(CrashReports.isWorthReporting(const FlutterErrorDetails(exception: 'x', silent: true)), isFalse);
    expect(CrashReports.isWorthReporting(const FlutterErrorDetails(exception: 'x', library: 'widgets library')), isTrue);
  });
}
