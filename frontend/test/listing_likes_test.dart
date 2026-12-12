import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/features/listing/screens/listing_page.dart';
import 'package:frontend/features/login/services/auth_service.dart';
import 'package:frontend/features/saved/providers/saved_listings_controller.dart';
import 'package:frontend/shared/data/api_request.dart';
import 'package:frontend/shared/data/session_store.dart';
import 'package:frontend/shared/data/synthetic_records.dart';

import 'support/fake_api.dart';

const _me = <String, dynamic>{'user_id': 7, 'first_name': 'Leonard', 'last_name': 'Cruz', 'email': 'leonard@kubo.local'};

// The card the page opens on: from the feed, so it does not know whether
// its count holds the viewer's save.
const _card = SyntheticListingRecord(
  id: '12',
  title: 'Calamansi',
  price: 'PHP 80 / kg',
  locationLabel: 'Malolos',
  regionLabel: 'Region III',
  sellerLabel: 'Maria Santos',
  imageAssetPath: 'assets/images/Placeholder_img.png',
  productId: 12,
  sellerId: 99,
);

Map<String, Object?> _listing({required int likes, required bool savedByMe}) => {
      'product_id': 12,
      'seller_id': 99,
      'crop_name': 'Calamansi',
      'base_price': 80,
      'unit_measurement': 'kg',
      'available_quantity': 5,
      'status': 'available',
      'seller_name': 'Maria Santos',
      'location_label': 'Malolos',
      'region_label': 'Region III',
      'images': <String>[],
      'like_count': likes,
      'saved_by_viewer': savedByMe,
    };

void main() {
  // SavedListingsController is app-wide and keeps the client it was first
  // made with, so every test here talks to this one fake, re-routed per test.
  final api = FakeApi();
  void route(Map<String, FakeRoute> routes) {
    api.routes
      ..clear()
      ..addAll(routes);
    api.requests.clear();
  }

  setUp(() {
    AuthService.store = MemorySessionStore();
    AuthService.currentUser = Map<String, dynamic>.of(_me);
    ApiSession.token = 'test.token';
  });
  tearDown(() async => AuthService.logout());

  Future<void> tapHeart(WidgetTester tester, String tooltip) async {
    await api.run(() async {
      await tester.tap(find.byTooltip(tooltip).first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
    });
    await tester.pump(const Duration(seconds: 5));
  }

  testWidgets('the like count goes up when the viewer saves the listing, and back down when they unsave it', (tester) async {
    route({
      'GET /products/12': (_) => _listing(likes: 4, savedByMe: false),
      'GET /saved-listings': (_) => <int>[],
      'POST /saved-listings': (_) => null,
      'DELETE /saved-listings/12': (_) => null,
    });
    await api.run(() async {
      await SavedListingsController.instance.loadIds();
      await tester.pumpWidget(const MaterialApp(home: ListingPage(listing: _card)));
      await tester.pump(const Duration(milliseconds: 50));
    });
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('4 likes'), findsOneWidget);

    await tapHeart(tester, 'Save listing');
    expect(api.requests.where((r) => r.method == 'POST'), hasLength(1));
    expect(find.text('5 likes'), findsOneWidget);

    await tapHeart(tester, 'Remove from saved');
    expect(api.requests.where((r) => r.method == 'DELETE'), hasLength(1));
    expect(find.text('4 likes'), findsOneWidget);
  });

  testWidgets("a listing the viewer had saved already counts their save once", (tester) async {
    route({
      'GET /products/12': (_) => _listing(likes: 1, savedByMe: true),
      'GET /saved-listings': (_) => <int>[12],
      'DELETE /saved-listings/12': (_) => null,
    });
    await api.run(() async {
      await SavedListingsController.instance.loadIds();
      await tester.pumpWidget(const MaterialApp(home: ListingPage(listing: _card)));
      await tester.pump(const Duration(milliseconds: 50));
    });
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('1 like'), findsOneWidget);

    await tapHeart(tester, 'Remove from saved');
    expect(find.text('0 likes'), findsOneWidget);
  });
}
