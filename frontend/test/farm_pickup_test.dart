import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/features/listing/screens/create_listing_page.dart';
import 'package:frontend/features/listing/widgets/fulfillment_picker.dart';
import 'package:frontend/features/listing/widgets/listing_form_fields.dart';
import 'package:frontend/features/login/services/auth_service.dart';
import 'package:frontend/features/orders/screens/hand_over_page.dart';
import 'package:frontend/features/orders/screens/order_page.dart';
import 'package:frontend/features/orders/widgets/farm_pickup_map.dart';
import 'package:frontend/shared/data/api_request.dart';
import 'package:frontend/shared/data/fulfillment_service.dart';
import 'package:frontend/shared/data/negotiation_service.dart';
import 'package:frontend/shared/data/order_service.dart';
import 'package:frontend/shared/data/session_store.dart';
import 'package:latlong2/latlong.dart';

import 'support/fake_api.dart';

// Pickup at the seller's farm: a listing offers it once the farm is verified,
// the buyer picks it in the offer seeing only the town, and the order then
// carries the farm's place for its buyer and seller.
void main() {
  const seller = <String, dynamic>{'user_id': 99, 'first_name': 'Maria', 'last_name': 'Santos', 'email': 'maria@kubo.local'};
  const buyer = <String, dynamic>{'user_id': 7, 'first_name': 'Juan', 'last_name': 'Dela Cruz', 'email': 'juan@kubo.local'};

  Map<String, dynamic> farmOrder({String status = 'pending', bool withPlace = true}) => {
        'order_id': 12,
        'negotiation_id': 5,
        'conversation_id': 4,
        'buyer_id': 7,
        'seller_id': 99,
        'buyer_name': 'Juan Dela Cruz',
        'seller_name': 'Maria Santos',
        'product_id': 8,
        'crop_name': 'Calamansi',
        'unit_measurement': 'kg',
        'quantity': 10,
        'negotiated_price': 80,
        'total_amount': 800,
        'order_status': status,
        'delivery_method': 'farm',
        'drop_off_center_id': null,
        'courier_name': null,
        'tracking_number': null,
        'handover_photos': const <String>[],
        'pickup_address': withPlace ? 'Purok 4, BULIHAN, MALOLOS CITY, BULACAN' : null,
        'pickup_landmark': withPlace ? 'Beside the chapel' : null,
        'pickup_latitude': withPlace ? 14.8613 : null,
        'pickup_longitude': withPlace ? 120.8092 : null,
        'shipped_at': status == 'pending' ? null : '2026-11-12T03:00:00.000Z',
        'order_date': '2026-11-10T02:00:00.000Z',
        'updated_at': '2026-11-10T02:00:00.000Z',
      };

  group('models', () {
    test('an offer for pickup at the farm reads and sends no center or courier', () {
      final terms = OfferFulfillment.fromJson({'delivery_method': 'farm', 'drop_off_center_id': null, 'courier_name': null})!;
      expect(terms, const OfferFulfillment.farm());
      expect(terms.isFarm, isTrue);
      expect(terms.isPickup, isFalse);
      expect(terms.buyerCollects, isTrue);
      expect(terms.label, 'Pickup at the farm');
      expect(terms.toJson(), {'delivery_method': 'farm'});
      expect(isCompleteFulfillment(terms), isTrue);
      expect(fulfillmentError(terms), isNull);
    });

    test('a farm pickup order carries the farm and reads as ready for pickup', () {
      final order = OrderRecord.fromJson(farmOrder(status: 'in transit'));
      expect(order.deliveryMethod, DeliveryMethod.farm);
      expect(order.isFarmPickup, isTrue);
      expect(order.isMeetup, isFalse);
      expect(order.buyerCollects, isTrue);
      expect(order.statusLabel, 'Ready for Pickup');
      expect(order.handoverLabel, 'Pickup at the farm');
      expect(order.pickupAddress, 'Purok 4, BULIHAN, MALOLOS CITY, BULACAN');
      expect(order.pickupLandmark, 'Beside the chapel');
      expect(order.hasPickupPoint, isTrue);
      expect(DeliveryMethod.parse('courier'), DeliveryMethod.courier);
      expect(DeliveryMethod.parse('meetup'), DeliveryMethod.meetup);
    });

    test('the map link points at the farm', () {
      expect(farmMapLink(const LatLng(14.8613, 120.8092)), 'https://www.google.com/maps/search/?api=1&query=14.861300,120.809200');
    });
  });

  group('FulfillmentPicker', () {
    final reach = SellerFulfillment.fromJson({
      'seller_id': 99,
      'product_id': 8,
      'source': 'profile',
      'origin_label': 'MALOLOS CITY, BULACAN',
      'origin_region': 'Region III',
      'centers': const <dynamic>[],
      'couriers': [
        {'name': 'Lalamove', 'supported': true},
      ],
      'configured_centers': false,
      'configured_couriers': false,
    });

    Future<List<OfferFulfillment?>> pump(WidgetTester tester, {required bool allowsFarmPickup, OfferFulfillment? value}) async {
      final picks = <OfferFulfillment?>[];
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: FulfillmentPicker(
              reach: reach,
              allowsMeetup: true,
              allowsDelivery: true,
              allowsFarmPickup: allowsFarmPickup,
              farmTown: 'MALOLOS CITY',
              value: value,
              chooser: FulfillmentChooser.buyer,
              onChanged: picks.add,
            ),
          ),
        ),
      ));
      return picks;
    }

    testWidgets('a buyer can pick the farm, and sees only its town', (tester) async {
      final picks = await pump(tester, allowsFarmPickup: true);
      await tester.tap(find.byKey(const ValueKey('fulfillment-farm')));
      await tester.pump();
      expect(picks.single, const OfferFulfillment.farm());

      await pump(tester, allowsFarmPickup: true, value: const OfferFulfillment.farm());
      expect(find.text('Farm near MALOLOS CITY'), findsOneWidget);
      expect(find.text('You collect it at the farm. The exact place is shared once the deal is made.'), findsOneWidget);
    });

    testWidgets('a listing without farm pickup does not offer it', (tester) async {
      await pump(tester, allowsFarmPickup: false);
      expect(find.byKey(const ValueKey('fulfillment-farm')), findsNothing);
      expect(find.text('Pickup at the Farm'), findsNothing);
    });
  });

  group('order', () {
    late List<String> clipboard;

    setUp(() {
      AuthService.store = MemorySessionStore();
      ApiSession.token = 'test.token';
      clipboard = <String>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') clipboard.add((call.arguments as Map)['text'] as String);
        return null;
      });
    });

    tearDown(() async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null);
      await AuthService.logout();
    });

    Future<void> openOrder(WidgetTester tester, FakeApi api) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.75;
      addTearDown(tester.view.reset);
      await api.run(() async {
        await tester.pumpWidget(const MaterialApp(home: OrderPage(orderId: 12, openChat: false)));
        await tester.pumpAndSettle();
      });
    }

    testWidgets('the buyer sees where the farm is and can copy a map link', (tester) async {
      AuthService.currentUser = Map<String, dynamic>.of(buyer);
      final api = FakeApi({'GET /orders/12': (_) => farmOrder()});
      await openOrder(tester, api);

      expect(find.text('Pickup'), findsOneWidget);
      expect(find.text('Pickup at the farm'), findsOneWidget);
      expect(find.text('Purok 4, BULIHAN, MALOLOS CITY, BULACAN'), findsOneWidget);
      expect(find.text('Beside the chapel'), findsOneWidget);
      expect(find.byType(FarmPickupMap), findsOneWidget);
      expect(find.text('Maria Santos is preparing your order for pickup at the farm.'), findsOneWidget);

      await tester.ensureVisible(find.byKey(const ValueKey('farm-pickup-copy-link')));
      await tester.tap(find.byKey(const ValueKey('farm-pickup-copy-link')));
      await tester.pump();
      expect(clipboard, ['https://www.google.com/maps/search/?api=1&query=14.861300,120.809200']);
    });

    testWidgets('an order whose seller deleted their account no longer shows the farm', (tester) async {
      AuthService.currentUser = Map<String, dynamic>.of(buyer);
      final api = FakeApi({'GET /orders/12': (_) => farmOrder(withPlace: false)});
      await openOrder(tester, api);

      expect(find.text('No longer available'), findsOneWidget);
      expect(find.byType(FarmPickupMap), findsNothing);
    });

    testWidgets('the seller marks it ready at the farm, with no courier', (tester) async {
      AuthService.currentUser = Map<String, dynamic>.of(seller);
      var current = farmOrder();
      final api = FakeApi({
        'GET /orders/12': (_) => current,
        'PATCH /orders/12': (_) => current = farmOrder(status: 'in transit'),
      });
      await openOrder(tester, api);

      await api.run(() async {
        await tester.ensureVisible(find.text('Mark as Ready for Pickup'));
        await tester.tap(find.text('Mark as Ready for Pickup'));
        await tester.pumpAndSettle();
        expect(find.byType(HandOverPage), findsOneWidget);
        expect(find.text('Ready at the Farm'), findsOneWidget);
        expect(find.text('Your farm'), findsOneWidget);
        expect(find.text('Landmark: Beside the chapel'), findsOneWidget);
        expect(find.text('Courier'), findsNothing);

        await tester.tap(find.text('Mark as Ready for Pickup'));
        await tester.pumpAndSettle();
      });

      final sent = jsonDecode(api.requests.lastWhere((r) => r.method == 'PATCH').body) as Map<String, dynamic>;
      expect(sent, {'action': 'ship', 'photos': <String>[]});
      expect(find.byType(HandOverPage), findsNothing);
      expect(find.text('Ready'), findsOneWidget);
      expect(find.text('Waiting for Juan Dela Cruz to pick it up and confirm.'), findsOneWidget);
    });
  });

  group('listing form', () {
    Map<String, dynamic> farm(String status) => {
          'address_id': 3,
          'region': 'REGION III',
          'province': 'BULACAN',
          'city_municipality': 'MALOLOS CITY',
          'barangay': 'BULIHAN',
          'zip_code': '3000',
          'street_details': 'Purok 4',
          'landmark': '',
          'latitude': 14.8613,
          'longitude': 120.8092,
          'verification_status': status,
        };

    setUp(() {
      AuthService.store = MemorySessionStore();
      ApiSession.token = 'test.token';
      AuthService.currentUser = Map<String, dynamic>.of(seller);
    });

    tearDown(() async => AuthService.logout());

    Future<ListingSwitchRow> openForm(WidgetTester tester, FakeApi api) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.75;
      addTearDown(tester.view.reset);
      await api.run(() async {
        await tester.pumpWidget(const MaterialApp(home: CreateListingPage()));
        await tester.pumpAndSettle();
      });
      final row = find.byKey(const ValueKey('listing-farm-pickup'));
      await tester.scrollUntilVisible(row, 300, scrollable: find.byType(Scrollable).first);
      return tester.widget<ListingSwitchRow>(row);
    }

    testWidgets('farm pickup can be turned on with a verified farm', (tester) async {
      final row = await openForm(tester, FakeApi({'GET /users/99/farm-address': (_) => farm('verified')}));
      expect(row.enabled, isTrue);
      expect(find.text('Buyers collect it at your farm. Before a deal they only see your town.'), findsOneWidget);
      expect(find.byKey(const ValueKey('listing-farm-location')), findsNothing);
    });

    testWidgets('a farm waiting for its check cannot offer farm pickup yet', (tester) async {
      final row = await openForm(tester, FakeApi({'GET /users/99/farm-address': (_) => farm('pending')}));
      expect(row.enabled, isFalse);
      expect(find.text('Available once Kubo checks your farm location'), findsOneWidget);
    });

    testWidgets('without a farm the seller is pointed to Farm Location', (tester) async {
      final row = await openForm(tester, FakeApi({'GET /users/99/farm-address': (_) => null}));
      expect(row.enabled, isFalse);
      expect(find.byKey(const ValueKey('listing-farm-location')), findsOneWidget);
      expect(find.text('Add Farm Location'), findsOneWidget);
    });
  });
}
