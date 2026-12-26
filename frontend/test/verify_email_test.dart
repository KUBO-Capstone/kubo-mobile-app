// Signing up with an email: the form, then the code sent to the address.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/features/login/screens/get_started_page.dart';
import 'package:frontend/features/login/screens/verify_email_page.dart';
import 'package:frontend/features/login/services/auth_service.dart';
import 'package:frontend/features/shell/screens/app_shell.dart';
import 'package:frontend/shared/data/api_request.dart';
import 'package:frontend/shared/data/app_preferences.dart';
import 'package:frontend/shared/data/chat_socket.dart';
import 'package:frontend/shared/data/session_store.dart';
import 'package:http/http.dart' as http;
import 'package:philippines_rpcmb/philippines_rpcmb.dart';

import 'support/fake_api.dart';

const _user = <String, dynamic>{
  'user_id': 7, 'first_name': 'Juan', 'last_name': 'Santos', 'email': 'juan@example.com',
  'contact_number': '+639171234567', 'preferred_address_id': 1, 'needs_legal_acceptance': false, 'token': 'new.token',
};

// Not pumpAndSettle: some screens animate for as long as they are open.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Finder _field(String text) => find.ancestor(of: find.text(text), matching: find.byType(TextField)).first;

Future<void> _fillForm(WidgetTester tester) async {
  await tester.enterText(_field('Write your first name here'), 'Juan');
  await tester.enterText(_field('Write your last name here'), 'Santos');
  await tester.enterText(_field('you@example.com'), 'Juan@Example.com');
  await tester.enterText(_field('Choose a password'), 'Password1!');
  await tester.enterText(_field('Type the same password again'), 'Password1!');
  await tester.enterText(_field('9XXXXXXXXX'), '9171234567');
  await tester.enterText(_field('e.g. 1000'), '1000');
  final ncr = philippineRegions.firstWhere((region) => region.id == 'NCR');
  tester.widget<DropdownButtonFormField<Region>>(find.byType(DropdownButtonFormField<Region>)).onChanged!(ncr);
  await tester.pump();
  tester
      .widget<DropdownButtonFormField<Municipality>>(find.byType(DropdownButtonFormField<Municipality>))
      .onChanged!(ncr.provinces.first.municipalities.first);
  await tester.pump();
  await tester.tap(find.byType(Checkbox));
  await tester.pump();
}

/// The server with the switch on: '' emails a code, 123456 is the right one.
FakeApi _server() => FakeApi({
      'POST /auth/register': (request) {
        final code = (jsonDecode(request.body) as Map)['email_code'];
        if (code == '123456') return _user;
        if (code != '') return FakeApi.refused(400, 'That code is wrong or has expired. Check your newest email from Kubo, or ask for a new code.');
        return http.Response(jsonEncode({'success': false, 'code': 'email_code_required', 'message': 'Enter the code we emailed you'}), 403,
            headers: {'content-type': 'application/json'});
      },
    });

List<Map<String, dynamic>> _signUps(FakeApi api) => [
      for (final request in api.requests)
        if (request.url.path.endsWith('/auth/register')) jsonDecode(request.body) as Map<String, dynamic>,
    ];

void main() {
  setUp(() {
    AuthService.store = MemorySessionStore();
    AppPreferences.instance = MemoryPreferences();
    AuthService.currentUser = null;
    ApiSession.token = null;
  });
  tearDown(() {
    AuthService.currentUser = null;
    ApiSession.token = null;
  });

  void bigScreen(WidgetTester tester) {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  Future<void> openCodePage(WidgetTester tester) async {
    await tester.pumpWidget(const MaterialApp(home: GetStartedPage()));
    await _fillForm(tester);
    await tester.tap(find.widgetWithText(ElevatedButton, 'Create Account'));
    await _settle(tester);
    expect(find.byType(VerifyEmailPage), findsOneWidget);
  }

  testWidgets('the app opens only after the right code', (tester) async {
    bigScreen(tester);
    final api = _server();
    await api.run(() async {
      await openCodePage(tester);
      expect(find.textContaining('juan@example.com'), findsOneWidget);
      expect(find.text('No email yet? Check your Spam folder too.'), findsOneWidget);
      expect(ApiSession.token, isNull, reason: 'no account yet');
      final create = find.widgetWithText(FilledButton, 'Create Account');

      await tester.enterText(_field('6-Digit Code'), '123');
      await tester.tap(create);
      await _settle(tester);
      expect(find.text('Enter the 6-digit code from the email.'), findsOneWidget);
      expect(_signUps(api), hasLength(1), reason: 'a short code is not sent');

      await tester.enterText(_field('6-Digit Code'), '111111');
      await tester.tap(create);
      await _settle(tester);
      expect(find.textContaining('That code is wrong'), findsOneWidget);
      expect(find.byType(VerifyEmailPage), findsOneWidget);

      await tester.tap(find.text('Send a New Code'));
      await _settle(tester);
      expect(find.text('A new code is on its way. The old one no longer works.'), findsOneWidget);
      expect(find.text('111111'), findsNothing);

      await tester.enterText(_field('6-Digit Code'), '123456');
      await tester.tap(create);
      await _settle(tester);
      // Under the first-time guide, which opens over Home.
      expect(find.byType(AppShell, skipOffstage: false), findsOneWidget);
      expect(find.byType(GetStartedPage, skipOffstage: false), findsNothing, reason: 'Back cannot return to the form');
      expect(ApiSession.token, 'new.token');
      expect(find.textContaining('A new code is on its way'), findsNothing);

      final sent = _signUps(api);
      expect(sent.map((body) => body['email_code']), ['', '111111', '', '123456']);
      // The same form every time, code aside.
      for (final body in sent) {
        expect({...body, 'email_code': null}, {...sent.first, 'email_code': null});
      }
      expect(sent.first, containsPair('email', 'juan@example.com'));
      expect(sent.first, containsPair('language', 'en'));

      ChatSocket.disconnect();
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 10));
    });
  });

  testWidgets('Use a Different Email returns to the form, still filled in', (tester) async {
    bigScreen(tester);
    final api = _server();
    await api.run(() async {
      await openCodePage(tester);
      await tester.tap(find.text('Use a Different Email'));
      await _settle(tester);
      expect(find.byType(VerifyEmailPage), findsNothing);
      expect(find.text('Juan'), findsOneWidget);
      expect(find.text('Santos'), findsOneWidget);

      await tester.enterText(_field('Juan@Example.com'), 'right@example.com');
      await tester.tap(find.widgetWithText(ElevatedButton, 'Create Account'));
      await _settle(tester);
      expect(find.textContaining('right@example.com'), findsWidgets);
      expect(_signUps(api).last, containsPair('email', 'right@example.com'));
    });
  });

  testWidgets('no code page when the server does not ask for a code', (tester) async {
    bigScreen(tester);
    await FakeApi({'POST /auth/register': (_) => _user}).run(() async {
      await tester.pumpWidget(const MaterialApp(home: GetStartedPage()));
      await _fillForm(tester);
      await tester.tap(find.widgetWithText(ElevatedButton, 'Create Account'));
      await _settle(tester);
      expect(find.byType(VerifyEmailPage), findsNothing);
      // Under the first-time guide, which opens over Home.
      expect(find.byType(AppShell, skipOffstage: false), findsOneWidget);
      ChatSocket.disconnect();
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 10));
    });
  });

  testWidgets('a code that could not be sent keeps the form open and says why', (tester) async {
    bigScreen(tester);
    const reason = 'We could not send your code. Please try again in a few minutes, or continue with Google.';
    await FakeApi({'POST /auth/register': (_) => FakeApi.refused(503, reason)}).run(() async {
      await tester.pumpWidget(const MaterialApp(home: GetStartedPage()));
      await _fillForm(tester);
      await tester.tap(find.widgetWithText(ElevatedButton, 'Create Account'));
      await _settle(tester);
      expect(find.text(reason), findsOneWidget);
      expect(find.byType(VerifyEmailPage), findsNothing);
    });
  });
}
