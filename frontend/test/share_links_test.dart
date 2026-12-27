import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/app.dart';
import 'package:frontend/core/constants/api_config.dart';
import 'package:frontend/features/listing/screens/listing_page.dart';
import 'package:frontend/features/login/services/auth_service.dart';
import 'package:frontend/features/profile/screens/profile_page.dart';
import 'package:frontend/features/share/share_link_router.dart';
import 'package:frontend/shared/data/api_request.dart';
import 'package:frontend/shared/data/session_store.dart';
import 'package:frontend/shared/data/share_service.dart';
import 'package:frontend/shared/data/synthetic_records.dart';

import 'support/fake_api.dart';

// Share links: https://<server>/s/<random code>. The Share item asks the
// server for the link and shares it; a tapped link opens the listing or
// profile in the app, after sign-in and the Terms if those come first.

const _code = 'k7Q2mX9aP3';
const _seller = 99;
const _buyer = 7;

const _listing = SyntheticListingRecord(
  id: '12',
  title: 'Calamansi',
  price: 'PHP 80 / kg',
  locationLabel: 'Malolos',
  regionLabel: 'Region III',
  sellerLabel: 'Maria Santos',
  imageAssetPath: 'assets/images/Placeholder_img.png',
  productId: 12,
  sellerId: _seller,
);

const _sellerProfile = {
  'user_id': _seller,
  'first_name': 'Maria',
  'last_name': 'Santos',
  'created_at': '2026-03-14T02:00:00.000Z',
  'followers_count': 0,
  'following_count': 0,
};

const _productJson = {
  'product_id': 12,
  'seller_id': _seller,
  'crop_name': 'Calamansi',
  'base_price': 80,
  'unit_measurement': 'kg',
  'seller_name': 'Maria Santos',
  'status': 'available',
};

final _tapped = Uri.parse('https://kubo-mobile-app.onrender.com/s/$_code');

/// What the share sheet was given, in order.
final List<Map<Object?, Object?>> _shared = [];

const _shareChannel = MethodChannel('dev.fluttercommunity.plus/share');

void _signIn({bool termsAccepted = true}) => AuthService.currentUser = <String, dynamic>{
      'user_id': _buyer,
      'first_name': 'Juan',
      'last_name': 'Cruz',
      'contact_number': '09171234567',
      'preferred_address_id': 1,
      'needs_legal_acceptance': !termsAccepted,
    };

Future<void> _openMenu(WidgetTester tester) async {
  await tester.tap(find.byTooltip('More options'));
  await tester.pumpAndSettle();
}

Future<void> _share(WidgetTester tester, FakeApi api) => api.run(() async {
      await _openMenu(tester);
      await tester.tap(find.text('Share'));
      await tester.pumpAndSettle();
    });

void main() {
  setUp(() {
    AuthService.store = MemorySessionStore();
    ApiSession.token = 'test.token';
    _signIn();
    _shared.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(_shareChannel, (call) async {
      _shared.add(call.arguments as Map<Object?, Object?>);
      return null;
    });
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(_shareChannel, null);
    ShareLinkRouter.clearPending();
    ShareLinkRouter.navigatorKey = null;
    ShareLinkRouter.messengerKey = null;
    AuthService.currentUser = null;
    ApiSession.token = null;
  });

  group('the link', () {
    test('is on the server the app talks to, with only the code in it', () {
      final link = ShareService.linkFor(_code);
      final server = Uri.parse(ApiConfig.baseUrl);
      expect(link.scheme, server.scheme);
      expect(link.host, server.host);
      expect(link.path, '/s/$_code');
      expect(link.hasQuery, isFalse);
      expect(link.toString(), isNot(contains('/api')));
    });

    test('is read back from a tapped link, and nothing else is', () {
      expect(ShareService.codeIn(_tapped), _code);
      expect(ShareService.codeIn(Uri.parse('https://kubo-mobile-app.onrender.com/s/$_code/')), _code);
      expect(ShareService.codeIn(Uri.parse('http://10.0.2.2:3000/s/$_code?fbclid=x')), _code);

      for (final other in [
        'https://kubo-mobile-app.onrender.com/s/k7Q2mX9aP',
        'https://kubo-mobile-app.onrender.com/s/k7Q2mX9aP3x',
        'https://kubo-mobile-app.onrender.com/s/k7Q2-X9aP3',
        'https://kubo-mobile-app.onrender.com/s/$_code/image',
        'https://kubo-mobile-app.onrender.com/listing/6',
        'https://kubo-mobile-app.onrender.com/$_code',
        'kubo://s/$_code',
      ]) {
        expect(ShareService.codeIn(Uri.parse(other)), isNull, reason: other);
      }
    });
  });

  group('sharing a listing', () {
    Future<FakeApi> openListing(WidgetTester tester, Map<String, FakeRoute> routes) async {
      final api = FakeApi(routes);
      await api.run(() async {
        await tester.pumpWidget(const MaterialApp(home: ListingPage(listing: _listing)));
        await tester.pumpAndSettle();
      });
      return api;
    }

    testWidgets('shares the random link the server gives, asked for once', (tester) async {
      final api = await openListing(tester, {'POST /share': (_) => {'code': _code}});
      await _share(tester, api);

      final asked = api.requests.where((r) => r.url.path == '/api/share').toList();
      expect(asked, hasLength(1));
      expect(jsonDecode(asked.single.body), {'type': 'listing', 'id': 12});
      expect(_shared, hasLength(1));
      final text = _shared.single['text'] as String;
      expect(text, contains('Calamansi, PHP 80 / kg in Malolos.'));
      expect(text, endsWith('See it on Kubo: ${ShareService.linkFor(_code)}'));
      expect(text, isNot(contains('/listing/')));
      expect(_shared.single['subject'], 'Calamansi on Kubo');

      await _share(tester, api);
      expect(api.requests.where((r) => r.url.path == '/api/share'), hasLength(1), reason: 'the link is kept');
      expect(_shared, hasLength(2));
      expect(_shared.last['text'], text);
    });

    testWidgets('says why when there is no link to share', (tester) async {
      final api = await openListing(tester, {
        'POST /share': (_) => FakeApi.refused(404, 'This listing is no longer on Kubo'),
      });
      await _share(tester, api);

      expect(_shared, isEmpty);
      expect(find.text('Could not make a share link. This listing is no longer on Kubo'), findsOneWidget);
    });
  });

  testWidgets("sharing a profile shares the profile's random link", (tester) async {
    final api = FakeApi({
      'GET /users/99/profile': (_) => _sellerProfile,
      'POST /share': (_) => {'code': _code},
    });
    await api.run(() async {
      await tester.pumpWidget(MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
              builder: (_) => ProfilePage.forSeller(sellerId: _seller, sellerName: 'Maria Santos'),
            )),
            child: const Text('Open'),
          ),
        ),
      ));
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
    });
    await _share(tester, api);

    final asked = api.requests.singleWhere((r) => r.url.path == '/api/share');
    expect(jsonDecode(asked.body), {'type': 'profile', 'id': _seller});
    final text = _shared.single['text'] as String;
    expect(text, startsWith('Maria Santos on Kubo'));
    expect(text, endsWith('View this profile: ${ShareService.linkFor(_code)}'));
    expect(text, isNot(contains('/profile/')));
  });

  group('a tapped link', () {
    final navigatorKey = GlobalKey<NavigatorState>();
    final messengerKey = GlobalKey<ScaffoldMessengerState>();

    Future<void> pumpApp(WidgetTester tester, FakeApi api) => api.run(() async {
          ShareLinkRouter.navigatorKey = navigatorKey;
          ShareLinkRouter.messengerKey = messengerKey;
          await tester.pumpWidget(MaterialApp(
            navigatorKey: navigatorKey,
            scaffoldMessengerKey: messengerKey,
            home: const Scaffold(body: Text('Home')),
          ));
        });

    Future<void> openPending(WidgetTester tester, FakeApi api) => api.run(() async {
          expect(ShareLinkRouter.openPending(navigatorKey.currentState!), isTrue);
          await tester.pumpAndSettle();
        });

    testWidgets('opens the listing it is for, over what was showing', (tester) async {
      final api = FakeApi({
        'GET /share/$_code': (_) => {'type': 'listing', 'id': 12},
        'GET /products/12': (_) => _productJson,
      });
      await pumpApp(tester, api);
      await ShareLinkRouter.handle(_tapped);
      expect(ShareLinkRouter.pendingCode, _code, reason: 'no app shell yet, so it waits');
      await openPending(tester, api);

      expect(find.byType(ListingPage), findsOneWidget);
      expect(tester.widget<ListingPage>(find.byType(ListingPage)).listing.productId, 12);
      expect(ShareLinkRouter.pendingCode, isNull);

      Navigator.of(tester.element(find.byType(ListingPage))).pop();
      await tester.pumpAndSettle();
      expect(find.text('Home'), findsOneWidget);
    });

    testWidgets('does not open a listing twice when it is already on screen', (tester) async {
      final api = FakeApi({
        'GET /share/$_code': (_) => {'type': 'listing', 'id': 12},
        'GET /products/12': (_) => _productJson,
      });
      await pumpApp(tester, api);
      // Opened from a card in the app, not from a link.
      await api.run(() async {
        unawaited(navigatorKey.currentState!.push(MaterialPageRoute<void>(builder: (_) => const ListingPage(listing: _listing))));
        await tester.pumpAndSettle();
      });
      int reads() => api.requests.where((r) => r.url.path == '/api/products/12').length;
      final before = reads();

      await ShareLinkRouter.handle(_tapped);
      await openPending(tester, api);

      expect(find.byType(ListingPage, skipOffstage: false), findsOneWidget);
      expect(reads(), before + 1, reason: 'the open page shows what is left now');
      navigatorKey.currentState!.pop();
      await tester.pumpAndSettle();
      expect(find.text('Home'), findsOneWidget);
    });

    testWidgets('opens over another listing, and over a page on top of the same one', (tester) async {
      final api = FakeApi({
        'GET /share/$_code': (_) => {'type': 'listing', 'id': 13},
        'GET /products/12': (_) => _productJson,
        'GET /products/13': (_) => {..._productJson, 'product_id': 13},
      });
      await pumpApp(tester, api);
      await api.run(() async {
        unawaited(navigatorKey.currentState!.push(MaterialPageRoute<void>(builder: (_) => const ListingPage(listing: _listing))));
        await tester.pumpAndSettle();
      });
      await ShareLinkRouter.handle(_tapped);
      await openPending(tester, api);
      expect(find.byType(ListingPage, skipOffstage: false), findsNWidgets(2));
      expect(tester.widget<ListingPage>(find.byType(ListingPage)).listing.productId, 13);

      await api.run(() async {
        unawaited(navigatorKey.currentState!.push(MaterialPageRoute<void>(builder: (_) => const Scaffold(body: Text('A half-typed message')))));
        await tester.pumpAndSettle();
      });
      await ShareLinkRouter.handle(_tapped);
      await openPending(tester, api);
      expect(find.byType(ListingPage), findsOneWidget);
      navigatorKey.currentState!.pop();
      await tester.pumpAndSettle();
      expect(find.text('A half-typed message'), findsOneWidget, reason: 'nothing typed is lost');
    });

    testWidgets('opens the profile it is for', (tester) async {
      final api = FakeApi({
        'GET /share/$_code': (_) => {'type': 'profile', 'id': _seller, 'name': 'Maria Santos'},
        'GET /users/99/profile': (_) => _sellerProfile,
      });
      await pumpApp(tester, api);
      await ShareLinkRouter.handle(_tapped);
      await openPending(tester, api);

      expect(find.byType(ProfilePage), findsOneWidget);
      expect(find.text('Maria Santos'), findsWidgets);
    });

    testWidgets('says so when what it was for is gone', (tester) async {
      final api = FakeApi({
        'GET /share/$_code': (_) => FakeApi.refused(404, 'This listing is no longer on Kubo'),
      });
      await pumpApp(tester, api);
      await ShareLinkRouter.handle(_tapped);
      await openPending(tester, api);

      expect(find.byType(ListingPage), findsNothing);
      expect(find.text('This listing is no longer on Kubo'), findsOneWidget);
    });

    testWidgets('waits while signed out or before the Terms are accepted', (tester) async {
      final api = FakeApi();
      await pumpApp(tester, api);

      AuthService.currentUser = null;
      await ShareLinkRouter.handle(_tapped);
      expect(ShareLinkRouter.openPending(navigatorKey.currentState!), isFalse);
      _signIn(termsAccepted: false);
      expect(ShareLinkRouter.openPending(navigatorKey.currentState!), isFalse);
      expect(ShareLinkRouter.pendingCode, _code);
      expect(api.requests, isEmpty);
    });

    for (final (how, end) in [
      ('logs out', () {
        ShareLinkRouter.clearPending();
        AuthService.currentUser = null;
      }),
      ('is signed out by the server', () => AuthService.currentUser = null),
    ]) {
      testWidgets('a link still loading when the user $how opens nothing', (tester) async {
        final answer = Completer<Object?>();
        final api = FakeApi({
          'GET /share/$_code': (_) => answer.future,
          'GET /products/12': (_) => _productJson,
        });
        await pumpApp(tester, api);
        await ShareLinkRouter.handle(_tapped);
        await api.run(() async {
          expect(ShareLinkRouter.openPending(navigatorKey.currentState!), isTrue);
          await tester.pump();
          end();
          answer.complete({'type': 'listing', 'id': 12});
          await tester.pumpAndSettle();
        });

        expect(find.byType(ListingPage), findsNothing);
        expect(find.text('Home'), findsOneWidget);
      });
    }

    testWidgets('a gone link says nothing once the user has logged out', (tester) async {
      final answer = Completer<Object?>();
      final api = FakeApi({'GET /share/$_code': (_) => answer.future});
      await pumpApp(tester, api);
      await ShareLinkRouter.handle(_tapped);
      await api.run(() async {
        expect(ShareLinkRouter.openPending(navigatorKey.currentState!), isTrue);
        await tester.pump();
        ShareLinkRouter.clearPending();
        AuthService.currentUser = null;
        answer.complete(FakeApi.refused(404, 'This listing is no longer on Kubo'));
        await tester.pumpAndSettle();
      });
      expect(find.text('This listing is no longer on Kubo'), findsNothing);
    });

    test('anything that is not a share link is ignored', () async {
      await ShareLinkRouter.handle(Uri.parse('https://kubo-mobile-app.onrender.com/listing/6'));
      await ShareLinkRouter.handle(Uri.parse('https://example.com/'));
      expect(ShareLinkRouter.pendingCode, isNull);
    });

    test('logging out forgets a waiting link', () async {
      AuthService.currentUser = null;
      await ShareLinkRouter.handle(_tapped);
      expect(ShareLinkRouter.pendingCode, _code);
      ShareLinkRouter.clearPending();
      expect(ShareLinkRouter.pendingCode, isNull);
    });

    test('links come from the stream it listens to', () async {
      AuthService.currentUser = null;
      final links = StreamController<Uri>();
      ShareLinkRouter.listen(links: links.stream);
      links.add(_tapped);
      await pumpEventQueue();
      expect(ShareLinkRouter.pendingCode, _code);
      await links.close();
    });
  });

  testWidgets('in the whole app, a link waits behind the Terms and opens once they are accepted', (tester) async {
    ApiSession.token = 'saved.token';
    _signIn(termsAccepted: false);
    final api = FakeApi({
      'GET /legal': (_) => {'version': '2026-12-20', 'documents': <dynamic>[]},
      'POST /legal/accept': (_) => {'version': '2026-12-20', 'needs_legal_acceptance': false},
      'GET /share/$_code': (_) => {'type': 'listing', 'id': 12},
      'GET /products/12': (_) => _productJson,
    });

    await api.run(() async {
      await tester.pumpWidget(const KuboApp());
      await tester.pumpAndSettle();
      await ShareLinkRouter.handle(_tapped);
      await tester.pumpAndSettle();
      expect(find.byType(ListingPage), findsNothing);
      expect(find.text('Our Terms and Privacy Policy'), findsOneWidget);

      await tester.tap(find.byKey(const Key('legal-agreement-checkbox')));
      await tester.tap(find.byKey(const Key('legal-update-accept')));
      await tester.pumpAndSettle();
    });

    expect(find.byType(ListingPage), findsOneWidget);
    expect(ShareLinkRouter.pendingCode, isNull);
    await AuthService.logout();
  });

  test('a tapped link opens in the Kubo already open, not inside the chat app', () {
    // With any other mode Android puts Kubo in the window of the app the link
    // was tapped in (Messenger), as a second copy next to an open one.
    final manifest = File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    final activity = RegExp(r'<activity\s+android:name="\.MainActivity".*?>', dotAll: true).firstMatch(manifest)?.group(0);
    expect(activity, contains('android:launchMode="singleTask"'));
  });
}
