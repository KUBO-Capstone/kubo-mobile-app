import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/features/explore/screens/explore_page.dart';
import 'package:frontend/features/login/services/auth_service.dart';
import 'package:frontend/shared/data/listing_feed_cache.dart';
import 'package:frontend/shared/data/listing_service.dart';
import 'package:frontend/shared/widgets/kubo_skeleton.dart';
import 'package:http/http.dart' as http;

import 'support/fake_api.dart';

// Home loads its feed a page at a time: the first page shows on its own,
// the next one comes as the user nears the bottom, a failed page can be
// retried from under the grid, and last time's first page shows at once
// while the fresh one loads.

Map<String, dynamic> _listingJson(int id, {String name = 'Sitaw'}) => {
      'product_id': id,
      'seller_id': 1,
      'crop_name': '$name $id',
      'base_price': 100,
      'unit_measurement': 'kg',
      'available_quantity': 10,
      'status': 'available',
      'seller_name': 'Selma Tester',
      'location_label': 'BAGUIO CITY',
      'region_label': 'CAR',
      'images': <String>[],
    };

http.Response _page(List<int> ids, String? nextCursor, {String name = 'Sitaw'}) => http.Response(
      jsonEncode({'success': true, 'data': [for (final id in ids) _listingJson(id, name: name)], 'next_cursor': nextCursor}),
      200,
      headers: {'content-type': 'application/json'},
    );

final _firstPage = [for (var i = 1; i <= ListingFeedPage.size; i++) i];

void main() {
  setUp(() {
    AuthService.currentUser = <String, dynamic>{'user_id': 7, 'first_name': 'Leonard', 'last_name': 'Cruz'};
  });

  tearDown(() {
    AuthService.currentUser = null;
    ListingFeedCache.instance = MemoryListingFeedCache(enabled: false);
  });

  Finder feedScroll() => find.byWidgetPredicate((widget) => widget is CustomScrollView).first;

  Iterable<http.Request> feedRequests(FakeApi api) =>
      api.requests.where((r) => r.url.path == '/api/products' && r.url.queryParameters.containsKey('limit'));

  testWidgets('shows the first page, then the next as the user nears the bottom', (tester) async {
    final api = FakeApi({
      'GET /products': (request) => request.url.queryParameters['cursor'] == 'p2'
          ? _page([21, 22, 23], null)
          : _page(_firstPage, 'p2'),
      'GET /bagsakan-centers': (_) => <Object>[],
    });
    await api.run(() async {
      await tester.pumpWidget(const MaterialApp(home: ExplorePage()));
      await tester.pumpAndSettle();
      expect(find.text('Sitaw 1'), findsOneWidget);
      expect(feedRequests(api).single.url.queryParameters['limit'], '${ListingFeedPage.size}');

      await tester.fling(feedScroll(), const Offset(0, -20000), 8000);
      await tester.pumpAndSettle();
      await tester.fling(feedScroll(), const Offset(0, -20000), 8000);
      await tester.pumpAndSettle();
    });

    expect(feedRequests(api).map((r) => r.url.queryParameters['cursor']), [null, 'p2']);
    expect(find.text('Sitaw 23'), findsOneWidget);
  });

  testWidgets('a failed next page offers Tap to retry, which loads it', (tester) async {
    var failNext = true;
    final api = FakeApi({
      'GET /products': (request) {
        if (request.url.queryParameters['cursor'] != 'p2') return _page(_firstPage, 'p2');
        if (failNext) {
          failNext = false;
          return http.Response('{"success":false,"message":"Server busy"}', 503);
        }
        return _page([21], null);
      },
      'GET /bagsakan-centers': (_) => <Object>[],
    });
    await api.run(() async {
      await tester.pumpWidget(const MaterialApp(home: ExplorePage()));
      await tester.pumpAndSettle();
      await tester.fling(feedScroll(), const Offset(0, -20000), 8000);
      await tester.pumpAndSettle();
      await tester.fling(feedScroll(), const Offset(0, -20000), 8000);
      await tester.pumpAndSettle();

      expect(find.text('Could not load more listings. Tap to retry'), findsOneWidget);
      // The cards already shown stay.
      expect(find.text('Sitaw 20'), findsOneWidget);

      await tester.tap(find.text('Could not load more listings. Tap to retry'));
      await tester.pumpAndSettle();
      await tester.fling(feedScroll(), const Offset(0, -20000), 8000);
      await tester.pumpAndSettle();
    });

    expect(find.text('Could not load more listings. Tap to retry'), findsNothing);
    expect(find.text('Sitaw 21'), findsOneWidget);
  });

  testWidgets('last time\'s first page shows at once, then the fresh one replaces it', (tester) async {
    final cache = MemoryListingFeedCache();
    await cache.write(ListingFeedPage(
      listings: const [],
      nextCursor: null,
      rows: [_listingJson(1, name: 'Cached')],
    ));
    ListingFeedCache.instance = cache;
    final fresh = Completer<void>();
    final api = FakeApi({
      'GET /products': (_) async {
        await fresh.future;
        return _page([1, 2], null, name: 'Fresh');
      },
      'GET /bagsakan-centers': (_) => <Object>[],
    });
    await api.run(() async {
      await tester.pumpWidget(const MaterialApp(home: ExplorePage()));
      await tester.pump();
      await tester.pump();
      // No placeholder cards: the cached page is already there.
      expect(find.text('Cached 1'), findsOneWidget);
      expect(find.byType(ListingGridSkeleton), findsNothing);

      fresh.complete();
      await tester.pumpAndSettle();
    });

    expect(find.text('Cached 1'), findsNothing);
    expect(find.text('Fresh 1'), findsOneWidget);
    // And the fresh page is what next launch opens on.
    final stored = await cache.read();
    expect(stored!.listings.map((l) => l.title), ['Fresh 1', 'Fresh 2']);
  });

  testWidgets('a region chip asks the server for that region, from page one', (tester) async {
    final api = FakeApi({
      'GET /products': (request) => _page([request.url.queryParameters['region'] == null ? 1 : 5], null),
      'GET /bagsakan-centers': (_) => <Object>[],
    });
    await api.run(() async {
      await tester.pumpWidget(const MaterialApp(home: ExplorePage()));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ChoiceChip, 'Region I'));
      await tester.pumpAndSettle();
    });

    final last = feedRequests(api).last.url.queryParameters;
    expect(last['region'], 'Region I');
    expect(last.containsKey('cursor'), isFalse);
    expect(find.text('Sitaw 5'), findsOneWidget);
  });
}
