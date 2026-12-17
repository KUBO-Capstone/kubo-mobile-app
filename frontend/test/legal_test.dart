import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:frontend/app.dart';
import 'package:frontend/features/legal/screens/legal_document_page.dart';
import 'package:frontend/features/legal/services/legal_service.dart';
import 'package:frontend/features/legal/widgets/legal_agreement.dart';
import 'package:frontend/features/login/services/auth_service.dart';
import 'package:frontend/features/login/services/google_auth.dart';
import 'package:frontend/features/notification/providers/notification_provider.dart';
import 'package:frontend/features/notification/services/notification_router.dart';
import 'package:frontend/features/orders/screens/order_page.dart';
import 'package:frontend/features/profile/widgets/delete_account_flow.dart';
import 'package:frontend/shared/data/api_request.dart';
import 'package:frontend/shared/data/session_store.dart';
import 'package:frontend/shared/widgets/kubo_bottom_navigation_bar.dart';

import 'support/fake_api.dart';

// Terms of Service, Privacy Policy, consent and deleting an account.
void main() {
  const user = <String, dynamic>{'user_id': 7, 'first_name': 'Ana', 'last_name': 'Reyes', 'email': 'ana@kubo.local'};

  final privacyDoc = {
    'slug': 'privacy',
    'title': 'Privacy Policy',
    'version': '2026-12-12',
    'blocks': [
      {'type': 'h1', 'content': [{'text': 'Privacy Policy'}]},
      {'type': 'h2', 'content': [{'text': '1. Who is responsible'}]},
      {'type': 'p', 'content': [{'text': 'Kubo is the '}, {'text': 'controller', 'bold': true}, {'text': '.'}]},
      {'type': 'li', 'content': [{'text': 'We do not sell your information.'}]},
      {'type': 'ol', 'number': 2, 'content': [{'text': 'Tap Delete Account.'}]},
    ],
  };

  setUp(() => AuthService.store = MemorySessionStore());

  tearDown(() async {
    GoogleAuth.pickerForTests = null;
    NotificationRouter.clearPending();
    await AuthService.logout();
  });

  Map<String, dynamic> body(FakeApi api, String path) =>
      jsonDecode(api.requests.lastWhere((r) => r.url.path == '/api$path').body) as Map<String, dynamic>;

  group('the documents', () {
    testWidgets('are drawn from what the server sends', (tester) async {
      final api = FakeApi({'GET /legal/privacy': (_) => privacyDoc});
      await api.run(() async {
        await tester.pumpWidget(const MaterialApp(home: LegalDocumentPage(doc: LegalDoc.privacy)));
        await tester.pumpAndSettle();
      });

      expect(find.text('1. Who is responsible'), findsOneWidget);
      expect(find.textContaining('controller', findRichText: true), findsOneWidget);
      expect(find.text('•'), findsOneWidget);
      expect(find.text('2.'), findsOneWidget);
    });

    testWidgets('offer to try again when the server cannot be reached', (tester) async {
      var calls = 0;
      final api = FakeApi({
        'GET /legal/terms': (_) => ++calls == 1 ? FakeApi.refused(500, 'Server error') : {...privacyDoc, 'title': 'Terms of Service'},
      });
      await api.run(() async {
        await tester.pumpWidget(const MaterialApp(home: LegalDocumentPage(doc: LegalDoc.terms)));
        await tester.pumpAndSettle();
        expect(find.text('Server error'), findsOneWidget);
        await tester.tap(find.text('Try again'));
        await tester.pumpAndSettle();
      });
      expect(find.text('1. Who is responsible'), findsOneWidget);
    });
  });

  group('agreeing at sign-up', () {
    testWidgets('the box starts unticked, and its links open the documents', (tester) async {
      var agreed = false;
      final api = FakeApi({'GET /legal/privacy': (_) => privacyDoc});
      await api.run(() async {
        await tester.pumpWidget(MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) => LegalAgreementCheckbox(
                value: agreed,
                onChanged: (value) => setState(() => agreed = value),
              ),
            ),
          ),
        ));
        expect(tester.widget<Checkbox>(find.byType(Checkbox)).value, isFalse);

        await tester.tap(find.byType(Checkbox));
        await tester.pump();
        expect(agreed, isTrue);

        // "Privacy Policy" is the second link in the sentence.
        final sentence = tester.widget<RichText>(find.descendant(of: find.byType(GestureDetector), matching: find.byType(RichText)).first);
        final spans = <TextSpan>[];
        sentence.text.visitChildren((span) {
          if (span is TextSpan && span.recognizer != null) spans.add(span);
          return true;
        });
        expect(spans.map((s) => s.text), ['Terms of Service', 'Privacy Policy']);
        (spans[1].recognizer! as dynamic).onTap();
        await tester.pumpAndSettle();
      });
      expect(find.byType(LegalDocumentPage), findsOneWidget);
    });

    test('sign-up tells the server the box was ticked', () async {
      final api = FakeApi({'POST /auth/register': (_) => {...user, 'token': 'new.token'}});
      await api.run(() async {
        final service = AuthService();
        await service.register(
          firstName: 'Ana', lastName: 'Reyes', email: 'ana@kubo.local', password: 'Str0ng!pass',
          contactNumber: '09171234567', region: 'NCR', province: '', cityMunicipality: 'Manila', zipCode: '1000',
          acceptedTerms: true,
        );
        service.dispose();
      });
      expect(body(api, '/auth/register')['accepted_terms'], isTrue);
    });
  });

  group('a first Google sign-in', () {
    FakeApi googleApi() => FakeApi({
          'POST /auth/google': (request) {
            final sent = jsonDecode(request.body) as Map<String, dynamic>;
            if (sent['accepted_terms'] != true) {
              return http.Response(
                jsonEncode({'success': false, 'code': 'terms_required', 'message': 'Please agree first.'}),
                403,
                headers: {'content-type': 'application/json'},
              );
            }
            return {...user, 'token': 'google.token'};
          },
        });

    test('asks for agreement, then sends the same Google token with it', () async {
      GoogleAuth.pickerForTests = () async => 'google-id-token';
      final api = googleApi();
      var asked = 0;
      await api.run(() async {
        final service = AuthService();
        await service.loginWithGoogle(confirmNewAccount: () async {
          asked++;
          return true;
        });
        service.dispose();
      });

      expect(asked, 1);
      expect(api.requests.map((r) => jsonDecode(r.body)['id_token']), ['google-id-token', 'google-id-token']);
      expect(body(api, '/auth/google')['accepted_terms'], isTrue);
      expect(AuthService.accessToken, 'google.token');
    });

    test('declining creates nothing and signs nobody in', () async {
      GoogleAuth.pickerForTests = () async => 'google-id-token';
      final api = googleApi();
      await api.run(() async {
        final service = AuthService();
        await expectLater(
          service.loginWithGoogle(confirmNewAccount: () async => false),
          throwsA(isA<GoogleSignInCancelled>()),
        );
        service.dispose();
      });

      expect(api.requests, hasLength(1));
      expect(AuthService.accessToken, isNull);
    });

    test('an existing account is never asked', () async {
      GoogleAuth.pickerForTests = () async => 'google-id-token';
      final api = FakeApi({'POST /auth/google': (_) => {...user, 'token': 'google.token'}});
      await api.run(() async {
        final service = AuthService();
        await service.loginWithGoogle(confirmNewAccount: () async => fail('asked an existing user'));
        service.dispose();
      });
      expect(AuthService.accessToken, 'google.token');
    });
  });

  group('when the documents change', () {
    testWidgets('the app shows only the agreement until it is accepted', (tester) async {
      ApiSession.token = 'saved.token';
      AuthService.currentUser = {...user, 'needs_legal_acceptance': true};
      final api = FakeApi({
        'GET /legal': (_) => {'version': '2026-12-12', 'documents': <dynamic>[]},
        'POST /legal/accept': (_) => {'version': '2026-12-12', 'needs_legal_acceptance': false},
      });

      await api.run(() async {
        await tester.pumpWidget(const KuboApp());
        await tester.pumpAndSettle();
        expect(find.text('Our Terms and Privacy Policy'), findsOneWidget);
        expect(find.byType(KuboBottomNavigationBar), findsNothing);

        // Accepting without ticking the box is not accepting.
        await tester.tap(find.byKey(const Key('legal-update-accept')));
        await tester.pumpAndSettle();
        expect(find.text('Tick the box to continue, or log out.'), findsOneWidget);
        expect(api.requests.where((r) => r.url.path == '/api/legal/accept'), isEmpty);

        await tester.tap(find.byKey(const Key('legal-agreement-checkbox')));
        await tester.tap(find.byKey(const Key('legal-update-accept')));
        await tester.pumpAndSettle();
      });

      expect(body(api, '/legal/accept')['version'], '2026-12-12');
      expect(find.byType(KuboBottomNavigationBar), findsOneWidget);
      expect(AuthService.currentUser?['needs_legal_acceptance'], isFalse);
    });

    test('a session the server has not answered for yet counts as not accepted', () {
      AuthService.currentUser = null;
      expect(AuthService.mustAcceptLegal, isFalse, reason: 'signed out');
      AuthService.currentUser = {...user};
      expect(AuthService.mustAcceptLegal, isTrue, reason: 'saved before the server said');
      AuthService.currentUser = {...user, 'needs_legal_acceptance': false};
      expect(AuthService.mustAcceptLegal, isFalse);
    });

    testWidgets('a notification waits behind the agreement and opens once it is accepted', (tester) async {
      ApiSession.token = 'saved.token';
      AuthService.currentUser = {...user, 'needs_legal_acceptance': true};
      final api = FakeApi({
        'GET /legal': (_) => {'version': '2026-12-12', 'documents': <dynamic>[]},
        'POST /legal/accept': (_) => {'version': '2026-12-12', 'needs_legal_acceptance': false},
      });

      await api.run(() async {
        await tester.pumpWidget(const KuboApp());
        await tester.pumpAndSettle();
        await NotificationRouter.open(const NotificationTarget(type: NotificationTargetType.order, orderId: 12));
        await tester.pumpAndSettle();
        expect(find.byType(OrderPage), findsNothing);
        expect(find.text('Our Terms and Privacy Policy'), findsOneWidget);

        await tester.tap(find.byKey(const Key('legal-agreement-checkbox')));
        await tester.tap(find.byKey(const Key('legal-update-accept')));
        await tester.pumpAndSettle();
      });

      expect(find.byType(OrderPage), findsOneWidget);
      expect(NotificationRouter.pending, isNull);
    });

    testWidgets('accepts the version that was shown; a newer one has to be read and ticked again', (tester) async {
      ApiSession.token = 'saved.token';
      AuthService.currentUser = {...user, 'needs_legal_acceptance': true};
      var current = '2026-12-12';
      final api = FakeApi({
        'GET /legal': (_) => {'version': current, 'documents': <dynamic>[]},
        'POST /legal/accept': (request) => (jsonDecode(request.body) as Map)['version'] == current
            ? {'version': current, 'needs_legal_acceptance': false}
            : FakeApi.refused(409, 'The Terms or Privacy Policy changed again.'),
      });

      await api.run(() async {
        await tester.pumpWidget(const KuboApp());
        await tester.pumpAndSettle();
        // Updated while the agreement was on screen.
        current = '2027-01-15';
        await tester.tap(find.byKey(const Key('legal-agreement-checkbox')));
        await tester.tap(find.byKey(const Key('legal-update-accept')));
        await tester.pumpAndSettle();

        expect(body(api, '/legal/accept')['version'], '2026-12-12', reason: 'the version on screen, not a newer one');
        expect(find.textContaining('were just updated'), findsOneWidget);
        expect(find.byType(KuboBottomNavigationBar), findsNothing);
        // Unticked: accepting again needs a fresh tick.
        await tester.tap(find.byKey(const Key('legal-update-accept')));
        await tester.pumpAndSettle();
        expect(find.text('Tick the box to continue, or log out.'), findsOneWidget);

        await tester.tap(find.byKey(const Key('legal-agreement-checkbox')));
        await tester.tap(find.byKey(const Key('legal-update-accept')));
        await tester.pumpAndSettle();
      });

      expect(body(api, '/legal/accept')['version'], '2027-01-15');
      expect(find.byType(KuboBottomNavigationBar), findsOneWidget);
    });

    testWidgets('orders in progress can be reached without accepting', (tester) async {
      ApiSession.token = 'saved.token';
      AuthService.currentUser = {...user, 'needs_legal_acceptance': true};
      final api = FakeApi({
        'GET /legal': (_) => {'version': '2026-12-12', 'documents': <dynamic>[]},
        'GET /orders': (_) => <dynamic>[],
      });

      await api.run(() async {
        await tester.pumpWidget(const KuboApp());
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('legal-update-orders')));
        await tester.pumpAndSettle();
      });

      expect(find.text('ORDERS IN PROGRESS'), findsOneWidget);
      expect(find.text('You have no orders in progress.'), findsOneWidget);
      expect(api.requests.where((r) => r.url.path == '/api/legal/accept'), isEmpty);
    });

    testWidgets('an order opened from there has no way into the chat', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.75;
      addTearDown(tester.view.reset);
      ApiSession.token = 'saved.token';
      AuthService.currentUser = {...user, 'needs_legal_acceptance': true};
      final order = {
        'order_id': 12, 'negotiation_id': 5, 'conversation_id': 4, 'buyer_id': 7, 'seller_id': 99,
        'buyer_name': 'Ana Reyes', 'seller_name': 'Maria Santos', 'product_id': 8, 'crop_name': 'Calamansi',
        'unit_measurement': 'kg', 'quantity': 10, 'negotiated_price': 80, 'total_amount': 800,
        'order_status': 'in transit', 'delivery_method': 'courier', 'courier_name': 'Lalamove',
        'order_date': '2026-11-10T02:00:00.000Z', 'updated_at': '2026-11-10T02:00:00.000Z',
      };
      final api = FakeApi({
        'GET /legal': (_) => {'version': '2026-12-12', 'documents': <dynamic>[]},
        'GET /orders': (_) => [order],
        'GET /orders/12': (_) => order,
      });

      await api.run(() async {
        await tester.pumpWidget(const KuboApp());
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('legal-update-orders')));
        await tester.pumpAndSettle();
        await tester.tap(find.textContaining('Calamansi').first);
        await tester.pumpAndSettle();
      });

      expect(find.byType(OrderPage), findsOneWidget);
      expect(find.text('Order Received'), findsWidgets, reason: 'the order can still be finished');
      expect(find.textContaining('Open Chat'), findsNothing);
    });

    test('a session check that answers after accepting does not bring the agreement back', () async {
      ApiSession.token = 'saved.token';
      AuthService.currentUser = {...user, 'needs_legal_acceptance': true};
      final answer = Completer<void>();
      final api = FakeApi({
        'GET /auth/me': (_) async {
          await answer.future;
          // Read by the server before the acceptance was stored.
          return {...user, 'token': 'fresh.token', 'needs_legal_acceptance': true};
        },
      });

      await api.run(() async {
        final refresh = AuthService.refreshSession();
        await Future<void>.delayed(Duration.zero);
        AuthService.markLegalAccepted();
        answer.complete();
        await refresh;
      });

      expect(AuthService.accessToken, 'fresh.token', reason: 'the rest of the answer is still taken');
      expect(AuthService.mustAcceptLegal, isFalse);
    });
  });

  group('deleting the account', () {
    Future<void> openDialog(WidgetTester tester) async {
      await tester.pumpWidget(MaterialApp(
        routes: {'/': (_) => Scaffold(body: Builder(builder: (context) => TextButton(onPressed: () => confirmAndDeleteAccount(context), child: const Text('Delete'))))},
      ));
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
    }

    testWidgets('asks for the password, then deletes and signs out', (tester) async {
      ApiSession.token = 'saved.token';
      AuthService.currentUser = {...user, 'has_password': true};
      final api = FakeApi({'DELETE /users/7': (_) => {'message': 'Your account has been deleted.'}});

      await api.run(() async {
        await openDialog(tester);
        final confirm = find.byKey(const Key('delete-account-confirm'));
        expect(tester.widget<TextButton>(confirm).onPressed, isNull, reason: 'nothing typed yet');
        await tester.enterText(find.byKey(const Key('delete-account-confirmation')), 'Str0ng!pass');
        await tester.pump();
        await tester.tap(confirm);
        await tester.pumpAndSettle();
      });

      expect(body(api, '/users/7'), {'password': 'Str0ng!pass'});
      expect(api.requests.single.headers['Authorization'], 'Bearer saved.token');
      expect(AuthService.currentUser, isNull);
      expect(ApiSession.token, isNull);
    });

    testWidgets('a Google-only account types DELETE instead', (tester) async {
      ApiSession.token = 'saved.token';
      AuthService.currentUser = {...user, 'has_password': false};
      final api = FakeApi({'DELETE /users/7': (_) => {'message': 'Your account has been deleted.'}});

      await api.run(() async {
        await openDialog(tester);
        expect(find.text('Type DELETE to confirm'), findsOneWidget);
        await tester.enterText(find.byKey(const Key('delete-account-confirmation')), 'DELETE');
        await tester.pump();
        await tester.tap(find.byKey(const Key('delete-account-confirm')));
        await tester.pumpAndSettle();
      });

      expect(body(api, '/users/7'), {'confirm': 'DELETE'});
      expect(AuthService.currentUser, isNull);
    });

    testWidgets('a saved session that does not say whether there is a password asks the server first', (tester) async {
      ApiSession.token = 'saved.token';
      AuthService.currentUser = {...user};
      final api = FakeApi({
        'GET /auth/me': (_) => {...user, 'token': 'saved.token', 'has_password': false, 'needs_legal_acceptance': false},
      });

      await api.run(() async {
        await openDialog(tester);
      });

      expect(find.text('Type DELETE to confirm'), findsOneWidget);
      // The check restarted the chat socket; logging out closes it before the test ends.
      await AuthService.logout();
    });

    testWidgets('if the server cannot say, the dialog does not open', (tester) async {
      ApiSession.token = 'saved.token';
      AuthService.currentUser = {...user};
      final api = FakeApi({'GET /auth/me': (_) => FakeApi.refused(503, 'Down')});

      await api.run(() async {
        await openDialog(tester);
      });

      expect(find.text('Delete your account?'), findsNothing);
      expect(find.textContaining('Could not check your account'), findsOneWidget);
    });

    testWidgets('while deleting, Back and the document link do nothing', (tester) async {
      ApiSession.token = 'saved.token';
      AuthService.currentUser = {...user, 'has_password': true};
      final answer = Completer<void>();
      final api = FakeApi({
        'DELETE /users/7': (_) async {
          await answer.future;
          return FakeApi.refused(409, 'You have orders still in progress.');
        },
      });

      await api.run(() async {
        await openDialog(tester);
        await tester.enterText(find.byKey(const Key('delete-account-confirmation')), 'Str0ng!pass');
        await tester.pump();
        await tester.tap(find.byKey(const Key('delete-account-confirm')));
        await tester.pump();

        expect(tester.widget<TextButton>(find.widgetWithText(TextButton, 'What is deleted and what stays')).onPressed, isNull);
        await tester.binding.handlePopRoute();
        await tester.pump();
        expect(find.text('Delete your account?'), findsOneWidget, reason: 'Back did not close it');

        answer.complete();
        await tester.pumpAndSettle();
      });
      expect(find.text('You have orders still in progress.'), findsOneWidget);
    });

    testWidgets('a refusal (orders in progress) is shown and nothing changes', (tester) async {
      ApiSession.token = 'saved.token';
      AuthService.currentUser = {...user, 'has_password': true};
      final api = FakeApi({
        'DELETE /users/7': (_) => FakeApi.refused(409, 'You have orders still in progress.'),
      });

      await api.run(() async {
        await openDialog(tester);
        await tester.enterText(find.byKey(const Key('delete-account-confirmation')), 'Str0ng!pass');
        await tester.pump();
        await tester.tap(find.byKey(const Key('delete-account-confirm')));
        await tester.pumpAndSettle();
      });

      expect(find.text('You have orders still in progress.'), findsOneWidget);
      expect(AuthService.currentUser?['user_id'], 7);
      expect(ApiSession.token, 'saved.token');
    });
  });
}
