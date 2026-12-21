import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/features/chat/widgets/counter_offer_dialog.dart';
import 'package:frontend/features/listing/screens/create_listing_page.dart';
import 'package:frontend/features/listing/widgets/fulfillment_picker.dart';
import 'package:frontend/features/listing/widgets/listing_form_fields.dart';
import 'package:frontend/features/listing/widgets/make_offer_dialog.dart';
import 'package:frontend/features/login/services/auth_service.dart';
import 'package:frontend/features/orders/screens/hand_over_page.dart';
import 'package:frontend/features/orders/screens/order_page.dart';
import 'package:frontend/features/orders/widgets/farm_pickup_map.dart';
import 'package:frontend/shared/data/api_request.dart';
import 'package:frontend/shared/data/fulfillment_service.dart';
import 'package:frontend/shared/data/negotiation_service.dart';
import 'package:frontend/shared/data/order_service.dart';
import 'package:frontend/shared/data/session_store.dart';
import 'package:frontend/shared/data/synthetic_records.dart';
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

  group('offer and counter', () {
    setUp(() {
      AuthService.store = MemorySessionStore();
      AuthService.currentUser = <String, dynamic>{'user_id': 7, 'contact_number': '09171234567', 'preferred_address_id': 1};
    });
    tearDown(() => AuthService.currentUser = null);

    Future<void> open(WidgetTester tester, FakeApi api, void Function(BuildContext context) show) async {
      await api.run(() async {
        await tester.pumpWidget(MaterialApp(
          home: Scaffold(
            body: Builder(builder: (context) => TextButton(onPressed: () => show(context), child: const Text('Open'))),
          ),
        ));
        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();
      });
    }

    Future<void> tapShown(WidgetTester tester, Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    testWidgets('pickup at the farm can still be offered when the centers and couriers do not load', (tester) async {
      final listing = SyntheticListingRecord.fromJson({
        'product_id': 8,
        'seller_id': 99,
        'crop_name': 'Calamansi',
        'base_price': 80,
        'unit_measurement': 'kg',
        'available_quantity': 50,
        'status': 'available',
        'seller_name': 'Maria Santos',
        'location_label': 'MALOLOS CITY',
        'region_label': 'Region III',
        'allows_meetup': true,
        'allows_delivery': true,
        'farm_pickup_available': true,
        'images': <String>[],
      });
      // No 'GET /products/8/fulfillment': that lookup fails.
      final api = FakeApi({
        'POST /negotiations': (_) => {
              'negotiation_id': 5,
              'conversation_id': 4,
              'product_id': 8,
              'buyer_id': 7,
              'seller_id': 99,
              'offered_price': 80,
              'offered_quantity': 1,
              'status': 'pending',
              'delivery_method': 'farm',
            },
      });
      await open(tester, api, (context) => showMakeOfferDialog(context, listing));
      const loadError = "Could not load the seller's pickup and delivery options.";

      // The centers are what failed, so their choice says so.
      await tapShown(tester, find.text('Pickup'));
      expect(find.textContaining(loadError), findsOneWidget);
      expect(find.text('Try Again'), findsOneWidget);

      // The farm needs neither, so it can be picked and sent.
      await tapShown(tester, find.byKey(const ValueKey('fulfillment-farm')));
      expect(find.textContaining(loadError), findsNothing);
      await tester.enterText(find.byType(TextField).first, '80');
      await tester.pump();
      await tester.tap(find.text('Make Offer'));
      await tester.pumpAndSettle();

      final post = api.requests.singleWhere((request) => request.method == 'POST');
      expect((jsonDecode(post.body) as Map<String, dynamic>)['delivery_method'], 'farm');
    });

    testWidgets('a counter on farm pickup the listing no longer offers needs another choice', (tester) async {
      final offer = NegotiationRecord.fromJson({
        'negotiation_id': 5,
        'conversation_id': 4,
        'product_id': 8,
        'buyer_id': 7,
        'seller_id': 99,
        'offered_price': 80,
        'offered_quantity': 10,
        'status': 'pending',
        'crop_name': 'Calamansi',
        'unit_measurement': 'kg',
        'base_price': 80,
        'delivery_method': 'farm',
        'farm_pickup_available': false,
      });
      final api = FakeApi({
        'GET /products/8/fulfillment': (_) => {
              'seller_id': 99,
              'product_id': 8,
              'centers': <Object>[],
              'couriers': [
                {'name': 'Lalamove', 'supported': true},
              ],
            },
      });
      CounterOffer? sent;
      var closed = false;
      await open(tester, api, (context) async {
        sent = await showCounterOfferDialog(context, offer, bySeller: false);
        closed = true;
      });
      expect(find.byKey(const ValueKey('fulfillment-farm')), findsNothing);

      // A new price alone would leave the farm on the table.
      await tester.enterText(find.byType(TextField).first, '90');
      await tester.pump();
      await tester.tap(find.text('Send Counter'));
      await tester.pumpAndSettle();
      expect(find.text('Please select a pickup or delivery option.'), findsOneWidget);
      expect(closed, isFalse);

      await tapShown(tester, find.text('Courier Delivery'));
      await tester.tap(find.text('Send Counter'));
      await tester.pumpAndSettle();
      expect(closed, isTrue);
      expect(sent?.price, 90);
      expect(sent?.fulfillment, const OfferFulfillment.courier(courierName: 'Lalamove'));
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
      // The order is one lazy list: scroll to what is below the fold.
      final hint = find.text('Maria Santos is preparing your order for pickup at the farm.');
      await tester.scrollUntilVisible(hint, 200, scrollable: find.byType(Scrollable).first);
      expect(hint, findsOneWidget);

      await tester.ensureVisible(find.byKey(const ValueKey('farm-pickup-copy-link')));
      await tester.tap(find.byKey(const ValueKey('farm-pickup-copy-link')));
      await tester.pump();
      expect(clipboard, ['https://www.google.com/maps/search/?api=1&query=14.861300,120.809200']);
    });

    testWidgets('Open in Maps shows the farm in a maps app, or copies the link when none opens', (tester) async {
      const maps = MethodChannel('kubo/maps');
      final calls = <Map<Object?, Object?>>[];
      var opens = true;
      final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(maps, (call) async {
        calls.add({'method': call.method, ...(call.arguments as Map)});
        return opens;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(maps, null));
      AuthService.currentUser = Map<String, dynamic>.of(buyer);
      await openOrder(tester, FakeApi({'GET /orders/12': (_) => farmOrder()}));

      final button = find.byKey(const ValueKey('farm-pickup-open-maps'));
      await tester.ensureVisible(button);
      await tester.tap(button);
      await tester.pump();
      expect(calls.single, {'method': 'open', 'latitude': 14.8613, 'longitude': 120.8092, 'label': "Maria Santos's farm"});
      expect(clipboard, isEmpty);

      opens = false;
      await tester.tap(button);
      await tester.pump();
      expect(clipboard, ['https://www.google.com/maps/search/?api=1&query=14.861300,120.809200']);
      expect(find.text('Could not open a maps app, so the map link was copied instead.'), findsOneWidget);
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
        await tester.scrollUntilVisible(find.text('Mark as Ready for Pickup'), 200, scrollable: find.byType(Scrollable).first);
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
      final waiting = find.text('Waiting for Juan Dela Cruz to pick it up and confirm.');
      await tester.scrollUntilVisible(waiting, 200, scrollable: find.byType(Scrollable).first);
      expect(waiting, findsOneWidget);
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
