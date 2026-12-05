import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/features/explore/screens/explore_page.dart';
import 'package:frontend/features/explore/widgets/listings_map.dart';
import 'package:frontend/features/login/services/auth_service.dart';
import 'package:frontend/shared/widgets/kubo_listing_card.dart';

import 'support/fake_api.dart';

Map<String, dynamic> _listingJson(int id) => {
      'product_id': id,
      'seller_id': 1,
      'crop_name': 'Sitaw $id',
      'base_price': 100,
      'unit_measurement': 'kg',
      'available_quantity': 10,
      'status': 'available',
      'seller_name': 'Selma Tester',
      'location_label': 'BAGUIO CITY',
      'region_label': 'CAR',
      'latitude': 16.41 + id / 100,
      'longitude': 120.59,
      'images': <String>[],
    };

// Home: swiping right to left goes from List View to Map View, and left to
// right comes back, without taking swipes away from the map or the chips.
void main() {
  setUp(() {
    AuthService.currentUser = <String, dynamic>{'user_id': 7, 'first_name': 'Leonard', 'last_name': 'Cruz'};
  });

  tearDown(() {
    AuthService.currentUser = null;
  });

  Future<void> pumpExplore(WidgetTester tester) async {
    final api = FakeApi({
      'GET /products': (_) => [for (var i = 1; i <= 3; i++) _listingJson(i)],
      'GET /bagsakan-centers': (_) => <Object>[],
    });
    await api.run(() async {
      await tester.pumpWidget(const MaterialApp(home: ExplorePage()));
      await tester.pumpAndSettle();
    });
  }

  /// A point in the feed, just above the region chips: not on any scroller
  /// of its own, and not on the map.
  Offset aboveChips(WidgetTester tester) {
    final chips = tester.getRect(find.byType(ChoiceChip).first);
    return Offset(tester.getSize(find.byType(ExplorePage)).width / 2, chips.top - 4);
  }

  testWidgets('swiping right to left opens Map View, and left to right comes back', (tester) async {
    await pumpExplore(tester);
    expect(find.byType(KuboListingCard), findsWidgets);
    expect(find.byType(ListingsMap), findsNothing);

    // Toward List View from List View: nothing there, nothing changes.
    await tester.flingFrom(aboveChips(tester), const Offset(300, 0), 1000);
    await tester.pumpAndSettle();
    expect(find.byType(ListingsMap), findsNothing);

    await tester.flingFrom(aboveChips(tester), const Offset(-300, 0), 1000);
    await tester.pumpAndSettle();
    expect(find.byType(ListingsMap), findsOneWidget);
    expect(find.byType(KuboListingCard), findsNothing);

    // A swipe on the map pans the map; the view stays.
    await tester.fling(find.byType(ListingsMap), const Offset(300, 0), 1000);
    await tester.pumpAndSettle();
    expect(find.byType(ListingsMap), findsOneWidget);

    await tester.flingFrom(aboveChips(tester), const Offset(300, 0), 1000);
    await tester.pumpAndSettle();
    expect(find.byType(ListingsMap), findsNothing);
    expect(find.byType(KuboListingCard), findsWidgets);
  });

  testWidgets('a short, slow drag springs back instead of switching', (tester) async {
    await pumpExplore(tester);

    await tester.dragFrom(aboveChips(tester), const Offset(-60, 0));
    await tester.pumpAndSettle();
    expect(find.byType(ListingsMap), findsNothing);
    expect(find.byType(KuboListingCard), findsWidgets);
  });

  testWidgets('swiping the region chips scrolls them and stays in List View', (tester) async {
    await pumpExplore(tester);
    final chips = find.byType(ChoiceChip);
    final before = tester.getTopLeft(chips.first).dx;

    await tester.fling(chips.at(1), const Offset(-300, 0), 1000);
    await tester.pumpAndSettle();

    expect(tester.getTopLeft(chips.first).dx, lessThan(before));
    expect(find.byType(ListingsMap), findsNothing);
  });
}
