import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/features/listing/screens/listing_page.dart';
import 'package:frontend/features/login/services/auth_service.dart';
import 'package:frontend/shared/data/api_request.dart';
import 'package:frontend/shared/data/session_store.dart';
import 'package:frontend/shared/data/synthetic_records.dart';

import 'support/fake_api.dart';

// The button beside Message on a listing follows the buyer's thread there,
// so a buyer who already has an offer open is not shown Make Offer.

const _listing = SyntheticListingRecord(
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

/// Buyer 7's thread on listing 12. [status] is the negotiation's; [history]
/// the offers in it, oldest first, as (offer_id, by, status); [orderStatus]
/// gives the accepted deal order 21 in that state.
Map<String, dynamic> _thread({
  String? status,
  List<(int, String, String)> history = const [],
  int withdrawalsUsed = 0,
  String? orderStatus,
}) => {
  if (orderStatus != null) ...{'order_id': 21, 'order_status': orderStatus},
  'conversation_id': 4,
  'buyer_id': 7,
  'seller_id': 99,
  'buyer_name': 'Juan Cruz',
  'seller_name': 'Maria Santos',
  'product_id': 12,
  'crop_name': 'Calamansi',
  'base_price': 80,
  'unit_measurement': 'kg',
  'product_status': 'available',
  'is_unread': false,
  if (status != null) ...{
    'negotiation_id': 5,
    'negotiation_status': status,
    'offered_price': 70,
    'offered_quantity': 5,
    'withdrawal_limit': 2,
    'my_withdrawals_used': withdrawalsUsed,
  },
  'offer_history': [
    for (final (id, by, step) in history)
      {'offer_id': id, 'negotiation_id': 5, 'actor_role': by, 'offered_price': 70, 'offered_quantity': 5, 'status': step},
  ],
};

Future<void> _open(WidgetTester tester, FakeApi api, {SyntheticListingRecord listing = _listing}) async {
  await api.run(() async {
    await tester.pumpWidget(MaterialApp(home: ListingPage(listing: listing)));
    await tester.pumpAndSettle();
  });
}

void main() {
  setUp(() {
    AuthService.store = MemorySessionStore();
    AuthService.currentUser = {'user_id': 7, 'first_name': 'Juan', 'last_name': 'Cruz'};
    ApiSession.token = 'test.token';
  });
  tearDown(() => AuthService.currentUser = null);

  testWidgets('Make Offer with no thread on the listing', (tester) async {
    await _open(tester, FakeApi({'GET /conversations/listing/12': (_) => null}));
    expect(find.text('Make Offer'), findsOneWidget);
    expect(find.text('Withdraw Offer'), findsNothing);
  });

  testWidgets('Make Offer when the server is older than the lookup (404)', (tester) async {
    await _open(tester, FakeApi());
    expect(find.text('Make Offer'), findsOneWidget);
  });

  testWidgets('Make Offer again once the last offer was declined', (tester) async {
    await _open(tester, FakeApi({'GET /conversations/listing/12': (_) => _thread(status: 'declined')}));
    expect(find.text('Make Offer'), findsOneWidget);
  });

  testWidgets('Withdraw Offer while the buyer\'s offer waits on the seller, and it withdraws that offer', (tester) async {
    var thread = _thread(status: 'pending', history: [(31, 'buyer', 'active')]);
    final api = FakeApi({
      'GET /conversations/listing/12': (_) => thread,
      'PATCH /negotiations/5': (_) {
        thread = _thread(status: 'declined', history: [(31, 'buyer', 'withdrawn')], withdrawalsUsed: 1);
        return {
          'negotiation_id': 5, 'conversation_id': 4, 'product_id': 12, 'buyer_id': 7, 'seller_id': 99,
          'offered_price': 70, 'offered_quantity': 5, 'status': 'declined',
        };
      },
    });
    await _open(tester, api);
    expect(find.text('Make Offer'), findsNothing);
    expect(find.text('Message'), findsOneWidget);

    await api.run(() async {
      await tester.tap(find.text('Withdraw Offer'));
      await tester.pumpAndSettle();
      expect(find.text('Withdraw your offer?'), findsOneWidget);
      expect(find.text('This closes the negotiation. You can make a new offer afterwards.'), findsOneWidget);
      await tester.tap(find.text('Withdraw Offer').last);
      await tester.pumpAndSettle();
    });

    final sent = api.requests.singleWhere((r) => r.method == 'PATCH');
    expect(jsonDecode(sent.body), {'action': 'withdraw', 'offer_id': 31});
    expect(find.text('Offer withdrawn.'), findsOneWidget);
    expect(find.text('Make Offer'), findsOneWidget);
    expect(find.text('Withdraw Offer'), findsNothing);
  });

  testWidgets('Keep It leaves the offer alone', (tester) async {
    final api = FakeApi({'GET /conversations/listing/12': (_) => _thread(status: 'pending', history: [(31, 'buyer', 'active')])});
    await _open(tester, api);
    await api.run(() async {
      await tester.tap(find.text('Withdraw Offer'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Keep It'));
      await tester.pumpAndSettle();
    });
    expect(api.requests.where((r) => r.method == 'PATCH'), isEmpty);
    expect(find.text('Withdraw Offer'), findsOneWidget);
  });

  testWidgets('a refused withdrawal says why and shows what is on the table now', (tester) async {
    var thread = _thread(status: 'pending', history: [(31, 'buyer', 'active')]);
    final api = FakeApi({
      'GET /conversations/listing/12': (_) => thread,
      'PATCH /negotiations/5': (_) {
        // The seller countered first.
        thread = _thread(status: 'countered', history: [(31, 'buyer', 'superseded'), (32, 'seller', 'active')]);
        return FakeApi.refused(409, 'This offer is yours to accept, counter or decline, not withdraw');
      },
    });
    await _open(tester, api);
    await api.run(() async {
      await tester.tap(find.text('Withdraw Offer'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Withdraw Offer').last);
      await tester.pumpAndSettle();
    });
    expect(find.text('This offer is yours to accept, counter or decline, not withdraw'), findsOneWidget);
    expect(find.text('View Counter'), findsOneWidget);
  });

  testWidgets('View Offer once the buyer\'s withdrawals on the listing are used up', (tester) async {
    await _open(
      tester,
      FakeApi({'GET /conversations/listing/12': (_) => _thread(status: 'pending', history: [(31, 'buyer', 'active')], withdrawalsUsed: 2)}),
    );
    expect(find.text('View Offer'), findsOneWidget);
    expect(find.text('Withdraw Offer'), findsNothing);
    expect(find.text('Make Offer'), findsNothing);
  });

  testWidgets('View Counter when the seller countered and it is the buyer\'s move', (tester) async {
    await _open(
      tester,
      FakeApi({
        'GET /conversations/listing/12': (_) => _thread(status: 'countered', history: [(31, 'buyer', 'superseded'), (32, 'seller', 'active')]),
      }),
    );
    expect(find.text('View Counter'), findsOneWidget);
    expect(find.text('Make Offer'), findsNothing);
  });

  for (final orderStatus in ['pending', 'in transit']) {
    testWidgets('View Order, not Make Offer, while the order is $orderStatus', (tester) async {
      final api = FakeApi({'GET /conversations/listing/12': (_) => _thread(status: 'accepted', orderStatus: orderStatus)});
      await _open(tester, api);
      expect(find.text('View Order'), findsOneWidget);
      expect(find.text('Make Offer'), findsNothing);

      // It opens the order itself.
      await api.run(() async {
        await tester.tap(find.text('View Order'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
      });
      expect(api.requests.where((r) => r.method == 'GET' && r.url.path.endsWith('/orders/21')), isNotEmpty);
    });
  }

  for (final orderStatus in ['delivered', 'cancelled']) {
    testWidgets('Make Offer again once the order is $orderStatus', (tester) async {
      await _open(tester, FakeApi({'GET /conversations/listing/12': (_) => _thread(status: 'accepted', orderStatus: orderStatus)}));
      expect(find.text('Make Offer'), findsOneWidget);
      expect(find.text('View Order'), findsNothing);
    });
  }

  testWidgets('Arrange Pickup for an accepted deal with no order yet', (tester) async {
    await _open(tester, FakeApi({'GET /conversations/listing/12': (_) => _thread(status: 'accepted')}));
    expect(find.text('Arrange Pickup'), findsOneWidget);
    expect(find.text('Make Offer'), findsNothing);
  });

  group('sold out', soldOutTests);

  testWidgets('signed out, the page does not look up a thread', (tester) async {
    AuthService.currentUser = null;
    final api = FakeApi();
    await _open(tester, api);
    expect(api.requests.where((r) => r.url.path.contains('/conversations/')), isEmpty);
    expect(find.text('Make Offer'), findsOneWidget);
  });

  testWidgets('the seller does not look up a thread on their own listing', (tester) async {
    AuthService.currentUser = {'user_id': 99, 'first_name': 'Maria', 'last_name': 'Santos'};
    final api = FakeApi();
    await _open(tester, api);
    expect(api.requests.where((r) => r.url.path.contains('/conversations/')), isEmpty);
    expect(find.text('Manage Listing'), findsOneWidget);
  });
}

// The offer that took the last of the stock leaves the listing sold out; the
// buyer still needs a way to their deal. Nobody else can offer.
void soldOutTests() {
  const soldOut = SyntheticListingRecord(
    id: '12',
    title: 'Calamansi',
    price: 'PHP 80 / kg',
    locationLabel: 'Malolos',
    regionLabel: 'Region III',
    sellerLabel: 'Maria Santos',
    imageAssetPath: 'assets/images/Placeholder_img.png',
    productId: 12,
    sellerId: 99,
    status: 'out of stock',
  );

  testWidgets('sold out with no deal there: Sold, and no Make Offer', (tester) async {
    await _open(tester, FakeApi({'GET /conversations/listing/12': (_) => null}), listing: soldOut);
    expect(find.text('Sold'), findsOneWidget);
    expect(find.text('Make Offer'), findsNothing);
    expect(find.text('Message'), findsNothing);
  });

  testWidgets('sold out once the deal is done: Sold again', (tester) async {
    await _open(
      tester,
      FakeApi({'GET /conversations/listing/12': (_) => _thread(status: 'accepted', orderStatus: 'delivered')}),
      listing: soldOut,
    );
    expect(find.text('Sold'), findsOneWidget);
    expect(find.text('Make Offer'), findsNothing);
  });

  testWidgets('sold out by the buyer\'s own deal: Arrange Pickup', (tester) async {
    await _open(tester, FakeApi({'GET /conversations/listing/12': (_) => _thread(status: 'accepted')}), listing: soldOut);
    expect(find.text('Arrange Pickup'), findsOneWidget);
    expect(find.text('Message'), findsOneWidget);
    expect(find.text('Sold'), findsNothing);
  });

  testWidgets('sold out with the buyer\'s order on its way: View Order', (tester) async {
    await _open(
      tester,
      FakeApi({'GET /conversations/listing/12': (_) => _thread(status: 'accepted', orderStatus: 'in transit')}),
      listing: soldOut,
    );
    expect(find.text('View Order'), findsOneWidget);
    expect(find.text('Sold'), findsNothing);
    expect(find.text('Make Offer'), findsNothing);
  });
}
