import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/features/guide/screens/guide_page.dart';
import 'package:frontend/features/login/screens/email_login_page.dart';
import 'package:frontend/features/login/screens/forgot_password_page.dart';
import 'package:frontend/features/login/services/auth_service.dart';
import 'package:frontend/features/shell/screens/app_shell.dart';
import 'package:frontend/l10n/l10n.dart';
import 'package:frontend/shared/data/api_request.dart';
import 'package:frontend/shared/data/app_preferences.dart';
import 'package:frontend/shared/data/chat_socket.dart';
import 'package:frontend/shared/data/session_store.dart';
import 'package:http/http.dart' as http;

import 'support/fake_api.dart';

Map<String, dynamic> _user(int id) => {
      'user_id': id,
      'first_name': 'Maria',
      'last_name': 'Santos',
      'email': 'maria@example.com',
      'contact_number': '09171234567',
      'preferred_address_id': 1,
      'needs_legal_acceptance': false,
    };

// Not pumpAndSettle: some screens animate for as long as they are open.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _finish(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 10));
}

http.Response _ok(Object? data) =>
    http.Response(jsonEncode({'success': true, 'data': data}), 200, headers: {'content-type': 'application/json'});

http.Response _wrongCode() => http.Response(
    jsonEncode({'success': false, 'message': 'That code is wrong or has expired. Check your newest email from Kubo, or ask for a new code.'}), 400,
    headers: {'content-type': 'application/json'});

Finder _field(String label) => find.ancestor(of: find.text(label), matching: find.byType(TextField)).first;

void main() {
  setUp(() {
    AuthService.store = MemorySessionStore();
    AuthService.currentUser = null;
    ApiSession.token = null;
  });
  tearDown(() {
    AuthService.currentUser = null;
    ApiSession.token = null;
  });

  group('the first-time guide', () {
    late MemoryPreferences preferences;

    setUp(() {
      preferences = MemoryPreferences();
      AppPreferences.instance = preferences;
      AuthService.currentUser = _user(7);
      ApiSession.token = 'test.token';
    });

    testWidgets('opens over Home once for each account', (tester) async {
      await FakeApi().run(() async {
        await tester.pumpWidget(const MaterialApp(home: AppShell()));
        await _settle(tester);
        expect(find.byType(GuidePage), findsOneWidget);
        await tester.tap(find.text('Skip'));
        await _settle(tester);
        expect(find.byType(GuidePage), findsNothing);
        await _finish(tester);

        await tester.pumpWidget(const MaterialApp(home: AppShell()));
        await _settle(tester);
        expect(find.byType(GuidePage), findsNothing, reason: 'account 7 has seen it');
        await _finish(tester);

        AuthService.currentUser = _user(8);
        await tester.pumpWidget(const MaterialApp(home: AppShell()));
        await _settle(tester);
        expect(find.byType(GuidePage), findsOneWidget, reason: 'someone else on the same phone');
        await _finish(tester);
      });
    });

    testWidgets('walks through selling, then closes', (tester) async {
      await tester.pumpWidget(MaterialApp(
        home: Builder(builder: (context) => TextButton(onPressed: () => Navigator.of(context).push(GuidePage.route()), child: const Text('open'))),
      ));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('I want to sell'));
      await tester.tap(find.text('I want to sell'));
      await tester.pumpAndSettle();
      for (final title in ['List your harvest', 'Check the market price', 'Answer offers']) {
        expect(find.text(title), findsOneWidget);
        await tester.tap(find.text('Next'));
        await tester.pumpAndSettle();
      }
      expect(find.text('Hand it over'), findsOneWidget);
      await tester.tap(find.text('Start Using Kubo'));
      await tester.pumpAndSettle();
      expect(find.text('open'), findsOneWidget);
    });

    testWidgets('the arrow beside Skip goes back a step, then closes it', (tester) async {
      await tester.pumpWidget(MaterialApp(
        home: Builder(builder: (context) => TextButton(onPressed: () => Navigator.of(context).push(GuidePage.route()), child: const Text('open'))),
      ));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      final back = find.byTooltip('Back');
      expect(tester.getCenter(back).dy, closeTo(tester.getCenter(find.text('Skip')).dy, 1));
      expect(tester.getCenter(back).dx, lessThan(60));

      await tester.ensureVisible(find.text('I want to buy'));
      await tester.tap(find.text('I want to buy'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
      await tester.tap(back);
      await tester.pumpAndSettle();
      expect(find.text('Find fresh produce'), findsOneWidget);
      await tester.tap(back);
      await tester.pumpAndSettle();
      expect(find.text('I want to buy'), findsOneWidget);
      await tester.tap(back);
      await tester.pumpAndSettle();
      expect(find.text('open'), findsOneWidget);
    });

    testWidgets('can be read in Filipino from its first page', (tester) async {
      AppLanguageController.instance.addListener(() => rebuildEverything(tester.binding.rootElement!));
      await tester.pumpWidget(const MaterialApp(home: GuidePage()));
      await tester.ensureVisible(find.text('Filipino'));
      await tester.tap(find.text('Filipino'));
      await tester.pumpAndSettle();
      expect(find.text('Gusto kong magbenta'), findsOneWidget);
      expect(preferences.values[AppPreferences.language], 'fil');
    });
  });

  group('forgot password', () {
    testWidgets('starts with the email typed on the login page', (tester) async {
      await tester.pumpWidget(const MaterialApp(home: EmailLoginPage()));
      await tester.enterText(find.byType(TextField).first, 'maria@example.com');
      await tester.ensureVisible(find.text('Forgot password?'));
      await tester.tap(find.text('Forgot password?'));
      await tester.pumpAndSettle();
      expect(find.byType(ForgotPasswordPage), findsOneWidget);
      expect(find.text('maria@example.com'), findsOneWidget);
    });

    testWidgets('the code is checked first, then a new password opens the app signed in', (tester) async {
      tester.view.physicalSize = const Size(800, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final api = FakeApi({
        'POST /auth/password-reset': (_) => null,
        'POST /auth/password-reset/verify': (request) => (jsonDecode(request.body) as Map)['code'] == '123456' ? _ok(null) : _wrongCode(),
        'POST /auth/password-reset/confirm': (request) =>
            (jsonDecode(request.body) as Map)['code'] == '123456' ? _ok({..._user(7), 'token': 'new.token'}) : _wrongCode(),
      });
      await api.run(() async {
        await tester.pumpWidget(const MaterialApp(home: ForgotPasswordPage()));
        await tester.tap(find.text('Send Code'));
        await _settle(tester);
        expect(api.requests, isEmpty, reason: 'no email yet');

        await tester.enterText(find.byType(TextField), 'maria@example.com');
        await tester.tap(find.text('Send Code'));
        await _settle(tester);
        expect(jsonDecode(api.requests.single.body), {'email': 'maria@example.com', 'language': 'en'});
        expect(find.text('New Password'), findsNothing, reason: 'the code comes first, alone');

        await tester.enterText(_field('6-Digit Code'), '123');
        await tester.tap(find.text('Verify Code'));
        await _settle(tester);
        expect(find.text('Enter the 6-digit code from the email.'), findsOneWidget);
        expect(api.requests, hasLength(1), reason: 'a short code is not sent');

        await tester.enterText(_field('6-Digit Code'), '111111');
        await tester.tap(find.text('Verify Code'));
        await _settle(tester);
        expect(find.textContaining('That code is wrong'), findsOneWidget);
        expect(find.text('New Password'), findsNothing);

        await tester.enterText(_field('6-Digit Code'), '123456');
        await tester.tap(find.text('Verify Code'));
        await _settle(tester);
        expect(jsonDecode(api.requests.last.body), {'email': 'maria@example.com', 'code': '123456'});
        expect(find.text('6-Digit Code'), findsNothing);
        expect(find.text('Code verified. Create a new password for maria@example.com.'), findsOneWidget);

        final sent = api.requests.length;
        await tester.enterText(_field('New Password'), 'weak');
        await tester.enterText(_field('Confirm New Password'), 'weak');
        await tester.tap(find.text('Set New Password'));
        await _settle(tester);
        expect(api.requests, hasLength(sent), reason: 'a weak password is not sent');

        await tester.enterText(_field('New Password'), 'Bago-2026!');
        await tester.enterText(_field('Confirm New Password'), 'Bago-2026!');
        await tester.tap(find.text('Set New Password'));
        await _settle(tester);
        final confirm = api.requests.singleWhere((request) => request.url.path.endsWith('/password-reset/confirm'));
        expect(jsonDecode(confirm.body), {'email': 'maria@example.com', 'code': '123456', 'new_password': 'Bago-2026!'});
        expect(find.byType(ForgotPasswordPage), findsNothing);
        expect(find.byType(AppShell), findsOneWidget);
        expect(ApiSession.token, 'new.token');
        ChatSocket.disconnect();
        await _finish(tester);
      });
    });

    testWidgets('back goes a step back, and a code that ran out returns to the code', (tester) async {
      tester.view.physicalSize = const Size(800, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final api = FakeApi({
        'POST /auth/password-reset': (_) => null,
        'POST /auth/password-reset/verify': (_) => _ok(null),
        'POST /auth/password-reset/confirm': (_) => _wrongCode(),
      });
      await api.run(() async {
        await tester.pumpWidget(MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const ForgotPasswordPage(email: 'maria@example.com'))),
              child: const Text('login'),
            ),
          ),
        ));
        await tester.tap(find.text('login'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Send Code'));
        await _settle(tester);
        await tester.enterText(_field('6-Digit Code'), '123456');
        await tester.tap(find.text('Verify Code'));
        await _settle(tester);
        expect(find.text('New Password'), findsOneWidget);

        await tester.tap(find.byTooltip('Back'));
        await _settle(tester);
        expect(find.text('Verify Code'), findsOneWidget, reason: 'back from the password is the code');
        await tester.tap(find.text('Verify Code'));
        await _settle(tester);

        await tester.enterText(_field('New Password'), 'Bago-2026!');
        await tester.enterText(_field('Confirm New Password'), 'Bago-2026!');
        await tester.tap(find.text('Set New Password'));
        await _settle(tester);
        expect(find.textContaining('That code is wrong'), findsOneWidget);
        expect(find.text('Verify Code'), findsOneWidget, reason: 'a new code is needed');

        await tester.tap(find.byTooltip('Back'));
        await _settle(tester);
        expect(find.text('Send Code'), findsOneWidget, reason: 'back from the code is the email');
        await tester.tap(find.byTooltip('Back'));
        await tester.pumpAndSettle();
        expect(find.byType(ForgotPasswordPage), findsNothing, reason: 'back from the email leaves');
        expect(find.text('login'), findsOneWidget);
      });
    });
  });
}
