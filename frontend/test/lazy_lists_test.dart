import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/features/explore/widgets/map_result_cards.dart';
import 'package:frontend/features/login/services/auth_service.dart';
import 'package:frontend/features/profile/screens/profile_page.dart';
import 'package:frontend/shared/data/api_request.dart';
import 'package:frontend/shared/data/session_store.dart';
import 'package:frontend/shared/data/synthetic_records.dart';
import 'package:frontend/shared/widgets/kubo_listing_card.dart';
import 'package:frontend/shared/widgets/kubo_save_button.dart';

import 'support/fake_api.dart';

// Long lists of photos build only the cards scrolled into view, so the
// photos further down are not fetched until they are about to show.
void main() {
  Map<String, dynamic> listing(int id) => {
        'product_id': id,
        'seller_id': 99,
        'crop_name': 'Onion $id',
        'category': 'vegetable',
        'base_price': 100,
        'available_quantity': 50,
        'unit_measurement': 'kg',
        'status': 'available',
        'seller_name': 'Maria Santos',
        'location_label': 'Cabanatuan City',
        'region_label': 'Region III',
        'images': ['https://example.test/listings/$id.webp'],
        'created_at': '2026-12-01T00:00:00.000Z',
      };

  setUp(() {
    AuthService.store = MemorySessionStore();
    AuthService.currentUser = const {'user_id': 7, 'first_name': 'Ana', 'last_name': 'Reyes', 'email': 'ana@kubo.local'};
    ApiSession.token = 'test.token';
  });
  tearDown(() async => AuthService.logout());

  testWidgets("a seller's profile with many listings builds only those on screen", (tester) async {
    final api = FakeApi({
      'GET /users/99/profile': (_) => {
            'user_id': 99,
            'first_name': 'Maria',
            'last_name': 'Santos',
            'followers_count': 0,
            'following_count': 0,
            'is_following': false,
            'profile_privacy': {'public_profile': true, 'show_bio': true, 'show_location': true, 'show_follow_lists': true},
          },
      'GET /products': (_) => [for (var id = 1; id <= 60; id++) listing(id)],
    });
    await api.run(() async {
      await tester.pumpWidget(MaterialApp(home: ProfilePage.forSeller(sellerId: 99, sellerName: 'Maria Santos')));
      await tester.pumpAndSettle();
    });

    final built = find.byType(KuboListingCard, skipOffstage: false).evaluate().length;
    expect(built, greaterThan(0));
    expect(built, lessThan(60));
    // Scrolling down builds the rest as they come into view.
    await api.run(() async {
      await tester.scrollUntilVisible(find.text('Onion 60'), 400, scrollable: find.byType(Scrollable).first);
      await tester.pumpAndSettle();
    });
    expect(find.text('Onion 60'), findsOneWidget);
  });

  testWidgets('the produce rows under the map build only those on screen', (tester) async {
    final listings = [for (var id = 1; id <= 80; id++) SyntheticListingRecord.fromJson(listing(id))];
    await FakeApi().run(() async {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(body: CustomScrollView(slivers: [MapListingCards(listings: listings)])),
      ));
      await tester.pump();
    });

    final built = find.byType(KuboSaveButton, skipOffstage: false).evaluate().length;
    expect(built, greaterThan(0));
    expect(built, lessThan(80));
  });
}
