import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/app.dart';
import 'package:frontend/features/chat/screens/chat_page.dart';
import 'package:frontend/features/chat/screens/messages_page.dart';
import 'package:frontend/features/deals/screens/deal_celebration_page.dart';
import 'package:frontend/features/earnings/screens/lifetime_earnings_page.dart';
import 'package:frontend/features/explore/screens/explore_page.dart';
import 'package:frontend/features/guide/screens/guide_page.dart';
import 'package:frontend/features/listing/screens/create_listing_page.dart';
import 'package:frontend/features/listing/screens/listing_page.dart';
import 'package:frontend/features/login/screens/create_account_page.dart';
import 'package:frontend/features/login/screens/email_login_page.dart';
import 'package:frontend/features/login/screens/forgot_password_page.dart';
import 'package:frontend/features/login/screens/verify_email_page.dart';
import 'package:frontend/features/login/screens/get_started_page.dart';
import 'package:frontend/features/login/screens/login_page.dart';
import 'package:frontend/features/login/services/auth_service.dart';
import 'package:frontend/features/market/screens/market_detail_page.dart';
import 'package:frontend/features/market/screens/market_product_page.dart';
import 'package:frontend/features/notification/screens/notification_page.dart';
import 'package:frontend/features/orders/screens/hand_over_page.dart';
import 'package:frontend/features/orders/screens/order_page.dart';
import 'package:frontend/features/orders/screens/place_order_page.dart';
import 'package:frontend/features/profile/screens/account_settings_page.dart';
import 'package:frontend/features/profile/screens/change_password_page.dart';
import 'package:frontend/features/profile/screens/edit_profile_page.dart';
import 'package:frontend/features/profile/screens/farm_location_page.dart';
import 'package:frontend/features/profile/screens/follow_list_page.dart';
import 'package:frontend/features/profile/screens/fulfillment_settings_page.dart';
import 'package:frontend/features/profile/screens/profile_page.dart';
import 'package:frontend/features/report/screens/report_page.dart';
import 'package:frontend/features/report/screens/report_target_page.dart';
import 'package:frontend/features/reviews/screens/produce_reviews_page.dart';
import 'package:frontend/features/reviews/screens/write_review_page.dart';
import 'package:frontend/features/saved/screens/saved_listings_page.dart';
import 'package:frontend/features/search/screens/search_results_page.dart';
import 'package:frontend/features/shell/providers/app_shell_controller.dart';
import 'package:frontend/features/shell/screens/app_shell.dart';
import 'package:frontend/l10n/l10n.dart';
import 'package:frontend/shared/data/api_request.dart';
import 'package:frontend/shared/data/negotiation_service.dart';
import 'package:frontend/shared/data/order_service.dart';
import 'package:frontend/shared/data/session_store.dart';
import 'package:frontend/shared/data/synthetic_records.dart';

import 'support/fake_api.dart';

// Opens every screen on small phones, large phones, a tablet and with the
// phone's text size turned up, and scrolls through it. Fails on anything that
// does not fit: the "BOTTOM OVERFLOWED BY 9.6 PIXELS" stripes.

/// Logical sizes: a phone's inches say little. A 6.5" phone can be 360 wide
/// and a 6.3" Pixel 9a 411.
const _devices = <(String, Size, double, AppLanguage)>[
  ('small phone', Size(320, 568), 1, AppLanguage.english),
  ('360-wide phone', Size(360, 800), 1, AppLanguage.english),
  ('360-wide phone, large text', Size(360, 800), 1.3, AppLanguage.english),
  ('Pixel 9a', Size(411, 923), 1, AppLanguage.english),
  ('Pixel 9a, largest text', Size(411, 923), 2, AppLanguage.english),
  ('tablet', Size(800, 1280), 1, AppLanguage.english),
  ('phone on its side', Size(800, 360), 1, AppLanguage.english),
  // Filipino runs longer than English.
  ('small phone in Filipino', Size(320, 568), 1, AppLanguage.filipino),
  ('360-wide phone in Filipino, large text', Size(360, 800), 1.3, AppLanguage.filipino),
  ('Pixel 9a in Filipino, largest text', Size(411, 923), 2, AppLanguage.filipino),
];

Map<String, dynamic> _listing(int id) => {
      'product_id': id,
      'seller_id': id.isEven ? 7 : 99,
      'crop_name': id == 2 ? 'Legendary extra long sweet lakatan bananas' : 'Sitaw $id',
      'base_price': 10000,
      'unit_measurement': 'kg',
      'available_quantity': 10,
      'status': 'available',
      'seller_name': 'Maria Concepcion Santos-Villanueva',
      'location_label': 'SAN JOSE DEL MONTE CITY',
      'region_label': 'REGION III',
      'province_label': 'BULACAN',
      'latitude': 14.8 + id / 100,
      'longitude': 121.04,
      'description': 'Fresh from the farm. ' * 12,
      'images': <String>['a.jpg'],
      'likes_count': 12,
      // The first listing also offers pickup at the seller's farm.
      'allows_farm_pickup': id == 1,
      'farm_pickup_available': id == 1,
      'seller_stats': {'member_since': '2025-03-14T02:00:00.000Z', 'completed_deals': 12, 'typical_offer_reply_minutes': 95},
    };

Map<String, dynamic> _user(int id) => {
      'user_id': id,
      'first_name': 'Maria Concepcion',
      'last_name': 'Santos-Villanueva',
      'email': 'maria.concepcion.santos@kubo.local',
      'contact_number': '09171234567',
      // Without one, Make Offer only asks to complete the profile.
      'preferred_address_id': 1,
      'addresses': [
        {'address_id': 1, 'region': 'REGION III', 'province': 'BULACAN', 'city_municipality': 'SAN JOSE DEL MONTE CITY', 'barangay': 'Muzon', 'street_details': '12 Sampaguita St.', 'zip_code': '3023', 'is_preferred': true},
      ],
      'bio': 'Third-generation rice farmer. ' * 5,
      'followers_count': 12345,
      'following_count': 6789,
      'completed_orders': 40,
      'is_following': false,
      'needs_legal_acceptance': false,
      'has_password': true,
      'profile_privacy': {'public_profile': true, 'show_bio': true, 'show_contact_number': true, 'show_location': true, 'show_follow_lists': true},
    };

Map<String, dynamic> _order(int id, String status, {String method = 'courier', int buyer = 7}) => {
      'order_id': id,
      'negotiation_id': id,
      'conversation_id': id,
      'buyer_id': buyer,
      'seller_id': buyer == 7 ? 99 : 7,
      'buyer_name': 'Juan Miguel Dela Cruz-Evangelista',
      'seller_name': 'Maria Concepcion Santos-Villanueva',
      'product_id': 8,
      'crop_name': 'Extra long sweet lakatan bananas',
      'unit_measurement': 'kg',
      'quantity': 1250,
      'negotiated_price': 10000,
      'total_amount': 12500000,
      'order_status': status,
      'delivery_method': method,
      if (method == 'courier') 'courier_name': 'Lalamove',
      if (method == 'meetup') ...{'drop_off_center_id': 1, 'center_name': 'Los Baños Kubo Bagsakan Center', 'center_location': 'Los Baños, Laguna'},
      if (method == 'farm') ...{
        'pickup_address': 'Purok 4 Sitio Malinis, BULIHAN, SAN JOSE DEL MONTE CITY, BULACAN',
        'pickup_landmark': 'Green gate beside the barangay chapel, across the basketball court',
        'pickup_latitude': 14.8613,
        'pickup_longitude': 120.8092,
      },
      'tracking_number': 'JT-PASTED-7712345678',
      'order_date': '2026-11-10T02:00:00.000Z',
      'updated_at': '2026-11-10T02:00:00.000Z',
    };

Map<String, dynamic> _conversation(int id, {String? negotiation}) => {
      'conversation_id': id,
      'buyer_id': 7,
      'seller_id': 99,
      'buyer_name': 'Juan Miguel Dela Cruz-Evangelista',
      'seller_name': 'Maria Concepcion Santos-Villanueva',
      'product_id': 8,
      'crop_name': 'Extra long sweet lakatan bananas',
      'base_price': 10000,
      'unit_measurement': 'kg',
      'seller_location': 'San Jose del Monte City, Bulacan',
      'is_unread': id.isEven,
      'last_message': 'Is this still available? I can pick it up at the bagsakan tomorrow morning.',
      'last_message_at': '2026-11-10T02:00:00.000Z',
      if (negotiation != null) ...{
        'negotiation_id': 5,
        'negotiation_status': negotiation,
        'offered_price': 9500,
        'offered_quantity': 1250,
        'delivery_method': 'courier',
        'courier_name': 'Lalamove',
      },
    };

Map<String, dynamic> _message(int id, String type) => {
      'message_id': '01A$id',
      'conversation_id': 4,
      'sender_id': id.isEven ? 7 : 99,
      'sender_name': 'Maria Concepcion',
      'content': 'Is this still available? I can pick it up at the bagsakan tomorrow.',
      'message_type': type,
      'sent_at': '2026-11-10T02:00:00.000Z',
      'negotiation_id': 5,
      'offer_id': id,
      'offer_price': 9500,
      'offer_quantity': 1250,
    };

Map<String, dynamic> _notification(int id) => {
      'notification_id': id,
      'is_read': id.isEven,
      'title': 'New offer on Extra long sweet lakatan bananas',
      'message': 'Juan Miguel Dela Cruz-Evangelista offered PHP 9,500 / kg for 1,250 kg of your listing.',
      'created_at': '2026-11-10T02:00:00.000Z',
      'recipient': {'name': 'Maria'},
    };

Map<String, dynamic> _review(int id) => {
      'review_id': id,
      'order_id': id,
      'reviewer_id': 12,
      'reviewee_id': 99,
      'reviewer_name': 'Juan Miguel Dela Cruz-Evangelista',
      'reviewer_role': 'buyer',
      'rating': 5,
      'comment': 'Very fresh and well packed. ' * 5,
      'tags': ['Fresh produce', 'Well packed', 'Fast to reply', 'Good price'],
      'photos': <String>[],
      'product_id': 8,
      'crop_name': 'Extra long sweet lakatan bananas',
      'created_at': '2026-11-10T02:00:00.000Z',
    };

Map<String, dynamic> _area(String type, String region, String regionName, String name, {String? city}) => {
      'region': region,
      'region_name': regionName,
      'area_type': type,
      'province_city': name,
      'city': city,
      'latitude': type == 'region' || city != null ? 14.6 : null,
      'longitude': type == 'region' || city != null ? 121 : null,
      'avg_price': 1234.56,
      'lowest_price': 1000.25,
      'highest_price': 1500.75,
      'sample_size': type == 'region' ? 97 : 1,
      'unit_measurement': 'kg',
      'as_of': '2026-12-03',
      'source': 'da-bantay-presyo',
      'change_pct': 120.5,
    };

Map<String, dynamic> _product(int id, String name) => {
      'market_product_id': id,
      'name': name,
      'groups': ['Vegetable'],
      'category': const ['Rice', 'Spices', 'Lowland Vegetables', 'Highland Vegetables'][id % 4],
      'unit_measurement': 'kg',
      'as_of': '2026-12-03',
      'source': 'da-bantay-presyo',
      'nationwide_avg': 1234.56,
      'change_pct': -120.5,
      'highest_price': 1500.75,
      'lowest_price': 1000.25,
      'areas': [_area('region', 'NCR', 'National Capital Region', ''), _area('region', 'BARMM', 'Bangsamoro Autonomous Region in Muslim Mindanao', '')],
      'markets': [
        _area('market', 'NCR', 'National Capital Region', 'Commonwealth Market', city: 'Quezon City'),
        _area('market', 'NCR', 'National Capital Region', 'Marikina Public Market', city: 'Marikina'),
        {
          ..._area('market', 'BARMM', 'Bangsamoro Autonomous Region in Muslim Mindanao', 'Datu Odin Sinsuat Public Market', city: 'Datu Odin Sinsuat'),
          'province_area': {'code': 'prov:15:maguindanao', 'name': 'Maguindanao', 'region_code': '15'},
          'city_latitude': 7.19,
          'city_longitude': 124.22,
        },
      ],
    };

final _fulfillment = {
  'source': 'profile',
  'seller_id': 7,
  'origin_label': 'San Jose del Monte City, Bulacan',
  'allows_meetup': true,
  'allows_delivery': true,
  'centers': [
    {'center_id': 1, 'location_name': 'Los Baños Kubo Bagsakan Center', 'location_label': 'Los Baños, Laguna', 'region_label': 'REGION IV-A', 'latitude': 14.17, 'longitude': 121.24, 'supported': true},
  ],
  'couriers': [
    for (final name in ['Lalamove', 'J&T Express', 'LBC']) {'name': name, 'supported': true},
  ],
};

final _routes = <String, FakeRoute>{
  'POST /auth/password-reset': (_) => null,
  'GET /products': (_) => [for (var i = 1; i <= 8; i++) _listing(i)],
  for (var i = 1; i <= 8; i++) ...{
    'GET /products/$i': (_) => _listing(i),
    'GET /products/$i/similar': (_) => [_listing(2), _listing(3), _listing(4)],
    'GET /products/$i/reviews': (_) => {'summary': {'average': 4.8, 'count': 2}, 'reviews': [_review(1), _review(2)]},
    'GET /products/$i/fulfillment': (_) => _fulfillment,
  },
  'GET /products/suggestions': (_) => [
        for (final text in ['Kamote', 'Extra long sweet lakatan', 'Sitaw', 'Okra']) {'text': text, 'listing_count': 12, 'image': 'a.jpg'},
      ],
  'GET /saved-listings': (request) =>
      request.url.queryParameters.containsKey('ids_only') ? <int>[1, 3] : [for (var i = 1; i <= 4; i++) _listing(i)],
  'GET /bagsakan-centers': (_) => _fulfillment['centers'],
  for (final id in [7, 99]) ...{
    'GET /users/$id/profile': (_) => _user(id),
    'GET /users/$id/followers': (_) => [_user(12), _user(13)],
    'GET /users/$id/following': (_) => [_user(12)],
    'GET /users/$id/reviews': (_) => {'summary': {'average': 4.8, 'count': 2}, 'reviews': [_review(1), _review(2)]},
    'GET /users/$id/fulfillment': (_) => _fulfillment,
    // The longest status, with every field filled.
    'GET /users/$id/farm-address': (_) => {
          'region': 'REGION IV-A', 'province': 'LAGUNA', 'city_municipality': 'LOS BAÑOS', 'barangay': 'Bagong Silang',
          'zip_code': '4030', 'street_details': 'Purok 7, Sitio Maligaya', 'landmark': 'Beside the old rice mill',
          'latitude': 14.1699, 'longitude': 121.2441, 'verification_status': 'rejected',
        },
    'GET /users/$id/earnings': (_) => {
          'total_earned': 12345678,
          'completed_orders': 40,
          'in_progress_total': 1234567,
          'in_progress_deals': 12,
          'first_sale_at': '2026-03-02',
          'top_listings': [
            for (var i = 1; i <= 3; i++)
              {'product_id': i, 'crop_name': 'Extra long sweet lakatan bananas', 'unit_measurement': 'kg', 'status': 'available', 'earned': 1234567, 'quantity_sold': 1250, 'orders': 20},
          ],
        },
  },
  'GET /orders': (_) => [_order(1, 'pending'), _order(2, 'in transit', buyer: 12), _order(3, 'delivered', method: 'meetup')],
  'GET /orders/1': (_) => _order(1, 'pending'),
  'GET /orders/2': (_) => _order(2, 'in transit', buyer: 12),
  'GET /orders/3': (_) => _order(3, 'delivered', method: 'meetup'),
  'GET /orders/4': (_) => _order(4, 'pending', method: 'farm'),
  'GET /orders/5': (_) => _order(5, 'in transit', method: 'farm', buyer: 12),
  'GET /conversations': (_) => [_conversation(3), _conversation(4, negotiation: 'pending')],
  'GET /conversations/4': (_) => _conversation(4, negotiation: 'pending'),
  // The buyer's thread on listings 3 and 5, for the offer button.
  'GET /conversations/listing/3': (_) => _conversation(4, negotiation: 'pending'),
  'GET /conversations/listing/5': (_) => _conversation(4, negotiation: 'countered'),
  'GET /conversations/4/messages': (_) => [_message(1, 'text'), _message(2, 'text'), _message(3, 'offer'), _message(4, 'offer_accepted')],
  'GET /notifications': (_) => [for (var i = 1; i <= 6; i++) _notification(i)],
  'GET /market/products': (_) => [
        for (final (i, name) in ['Ampalaya', 'Corn Cracked (Yellow, Feed Grade)', 'Ginger', 'Lettuce (Romaine)', 'Rice, Imported Premium'].indexed) _product(i + 1, name),
      ],
  'GET /market/products/1': (_) => _product(1, 'Corn Cracked (Yellow, Feed Grade)'),
  'GET /market/reference': (_) => {
        'market_product_id': 1, 'name': 'Corn Cracked (Yellow, Feed Grade)', 'unit_measurement': 'kg', 'source': 'psa-openstat',
        'price': 1234.56, 'area_level': 'city', 'area_name': 'San Jose del Monte City', 'nationwide_avg': 1200,
      },
  'GET /market/markets/m1': (_) => {
        'area_code': 'm1', 'name': 'Commonwealth Market', 'region_name': 'National Capital Region', 'city': 'Quezon City', 'province': 'Metro Manila',
        'location_basis': 'inferred', 'as_of': '2026-12-03',
        'commodities': [
          {'market_product_id': 1, 'name': 'Corn Cracked (Yellow, Feed Grade)', 'category': 'Corn', 'unit_measurement': 'kg', 'price': 1234.56, 'region_avg': 1200.5, 'vs_region_pct': -111.1, 'change_pct': 3},
        ],
      },
};

typedef _Act = Future<void> Function(WidgetTester tester);

Future<void> _tap(WidgetTester tester, Finder finder) async {
  // Lists build only what is near the screen.
  if (finder.evaluate().isEmpty) {
    await tester.scrollUntilVisible(finder, 200, scrollable: find.byWidgetPredicate((w) => w is Scrollable && w.axis == Axis.vertical).first);
  }
  await tester.ensureVisible(finder.first);
  await tester.pump();
  await tester.tap(finder.first, warnIfMissed: false);
  await _settle(tester);
}

// Not pumpAndSettle: some screens animate for as long as they are open.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

final _listingRecord = SyntheticListingRecord.fromJson(_listing(1));
final _ownListing = SyntheticListingRecord.fromJson(_listing(2));

final _offer = NegotiationRecord.fromJson({..._conversation(4, negotiation: 'accepted'), 'status': 'accepted', 'created_at': '2026-11-10T02:00:00.000Z'});

/// Every screen, with what to tap on it once open.
final _screens = <(String, Widget Function(), _Act?)>[
  ('login', () => const LoginPage(), null),
  ('email login', () => const EmailLoginPage(), null),
  ('forgot password', () => const ForgotPasswordPage(), null),
  ('forgot password, code sent', () => const ForgotPasswordPage(email: 'maria.concepcion@example.com'), (t) => _tap(t, find.text(tr('Send Code')))),
  ('guide', () => const GuidePage(), null),
  ('guide, first lesson', () => const GuidePage(), (t) => _tap(t, find.text(tr('Complete your profile')))),
  ('guide, a lesson', () => const GuidePage(), (t) => _tap(t, find.text(tr('Hand it over')))),
  ('explore menu', () => const AppShell(), (t) => _tap(t, find.byTooltip(tr('Menu')))),
  ('create account', () => const CreateAccountPage(), null),
  ('get started', () => const GetStartedPage(), null),
  ('verify email', () => VerifyEmailPage(email: 'maria.concepcion@example.com', signUp: (_) async {}), null),
  ('home', () => const AppShell(), null),
  ('home, long place name', () => const ExplorePage(initialLocationLabel: 'San Jose del Monte City'), null),
  ('results, long place name', () => const SearchResultsPage(query: 'sitaw', initialLocationLabel: 'San Jose del Monte City'), null),
  ('home map', () => const AppShell(), (t) => _tap(t, find.text(tr('Map View')))),
  ('home location filter', () => const AppShell(), (t) => _tap(t, find.text(tr('All')).first)),
  ('search', () => const AppShell(initialTab: AppTab.search), null),
  ('market', () => const AppShell(initialTab: AppTab.market), null),
  ('own profile', () => const AppShell(initialTab: AppTab.profile), null),
  ('own profile orders', () => const ProfilePage(), (t) => _tap(t, find.text(tr('Orders')))),
  ('own profile about', () => const ProfilePage(), (t) => _tap(t, find.text(tr('About')))),
  ('seller profile', () => ProfilePage.forSeller(sellerId: 99, sellerName: 'Maria Concepcion Santos-Villanueva'), null),
  ('search results', () => const SearchResultsPage(query: 'sitaw'), null),
  ('saved', () => const SavedListingsPage(), null),
  ('listing', () => ListingPage(listing: _listingRecord), null),
  ('own listing', () => ListingPage(listing: _ownListing), null),
  ('make offer', () => ListingPage(listing: _listingRecord), (t) async {
    await _tap(t, find.text(tr('Make Offer')));
    expect(find.text(tr('Your price per {unit}', {'unit': 'kg'})), findsOneWidget, reason: 'the offer form is open');
  }),
  ('make offer, farm pickup', () => ListingPage(listing: _listingRecord), (t) async {
    await _tap(t, find.text(tr('Make Offer')));
    await _tap(t, find.byKey(const ValueKey('fulfillment-farm')));
    expect(find.text(tr('Farm near {town}', {'town': 'SAN JOSE DEL MONTE CITY'})), findsOneWidget, reason: 'farm pickup is picked');
  }),
  ('listing, offer sent', () => ListingPage(listing: SyntheticListingRecord.fromJson(_listing(3))), (t) async {
    expect(find.text(tr('Withdraw Offer')), findsOneWidget);
  }),
  ('listing, countered', () => ListingPage(listing: SyntheticListingRecord.fromJson(_listing(5))), (t) async {
    expect(find.text(tr('View Counter')), findsOneWidget);
  }),
  ('withdraw offer', () => ListingPage(listing: SyntheticListingRecord.fromJson(_listing(3))), (t) async {
    await _tap(t, find.text(tr('Withdraw Offer')));
    expect(find.text(tr('Withdraw your {what}?', {'what': tr('offer')})), findsOneWidget, reason: 'the confirm dialog is open');
  }),
  ('create listing', () => const CreateListingPage(), null),
  ('edit listing', () => CreateListingPage(existing: _ownListing), null),
  ('commodity', () => const MarketProductPage(productId: 1, productName: 'Corn Cracked (Yellow, Feed Grade)'), null),
  ('commodity map', () => const MarketProductPage(productId: 1, productName: 'Corn Cracked (Yellow, Feed Grade)'), (t) => _tap(t, find.text(tr('Map')))),
  (
    'commodity town map',
    () => const MarketProductPage(productId: 1, productName: 'Corn Cracked (Yellow, Feed Grade)'),
    (t) async {
      await _tap(t, find.text(tr('Map')));
      for (final (dropdown, value) in [('market-region', 'Bangsamoro Autonomous Region in Muslim Mindanao'), ('market-province', 'prov:15:maguindanao')]) {
        t.widget<DropdownButton<String?>>(find.descendant(of: find.byKey(Key(dropdown)), matching: find.byType(DropdownButton<String?>))).onChanged!(value);
        await t.pump(const Duration(milliseconds: 50));
      }
      expect(find.textContaining('Datu Odin Sinsuat'), findsOneWidget);
    }
  ),
  (
    'commodity map, filters hidden',
    () => const MarketProductPage(productId: 1, productName: 'Corn Cracked (Yellow, Feed Grade)'),
    (t) async {
      await _tap(t, find.text(tr('Map')));
      t.widget<DropdownButton<String?>>(find.descendant(of: find.byKey(const Key('market-region')), matching: find.byType(DropdownButton<String?>))).onChanged!('Bangsamoro Autonomous Region in Muslim Mindanao');
      await t.pump(const Duration(milliseconds: 50));
      await _tap(t, find.byKey(const Key('market-filters-toggle')));
      expect(find.byKey(const Key('market-region')), findsNothing);
    }
  ),
  ('region markets', () => const MarketProductPage(productId: 1, productName: 'Corn Cracked (Yellow, Feed Grade)'), (t) => _tap(t, find.text('97 ${tr('markets')}'))),
  ('one market', () => const MarketDetailPage(code: 'm1', marketName: 'Commonwealth Market'), null),
  ('messages', () => const MessagesPage(), null),
  ('chat', () => const ChatPage(conversationId: 4), null),
  ('notifications', () => const NotificationPage(), null),
  ('order, buyer', () => const OrderPage(orderId: 1, openChat: false), null),
  ('order, seller', () => const OrderPage(orderId: 2, openChat: false), null),
  ('order, received', () => const OrderPage(orderId: 3, openChat: false), null),
  ('order, farm pickup', () => const OrderPage(orderId: 4, openChat: false), null),
  ('order, farm pickup ready', () => const OrderPage(orderId: 5, openChat: false), null),
  ('hand over, farm', () => HandOverPage(order: OrderRecord.fromJson(_order(4, 'pending', method: 'farm', buyer: 12)), uploadPhotos: (_) async => [], ship: (_) async => null), null),
  ('place order', () => PlaceOrderPage(offer: _offer), null),
  ('hand over', () => HandOverPage(order: OrderRecord.fromJson(_order(2, 'pending', buyer: 12)), uploadPhotos: (_) async => [], ship: (_) async => null), null),
  ('deal celebration', () => const DealCelebrationPage(isSeller: false, counterpartyName: 'Maria Concepcion Santos-Villanueva', cropName: 'Extra long sweet lakatan bananas', quantity: 1250, unit: 'kg', price: 10000, canReview: true), null),
  ('earnings', () => const LifetimeEarningsPage(), null),
  ('reviews', () => const ProduceReviewsPage(productId: 1, cropName: 'Sitaw', sellerName: 'Maria Concepcion'), null),
  ('write review', () => WriteReviewPage(order: OrderRecord.fromJson(_order(3, 'delivered')), initialRating: 5), null),
  ('report', () => const ReportPage(), null),
  ('report listing', () => ReportTargetPage.listing(listing: _listingRecord), null),
  ('account settings', () => AccountSettingsPage(user: _user(7), onLogout: () async {}), null),
  ('edit profile', () => EditProfilePage(user: _user(7)), null),
  ('change password', () => const ChangePasswordPage(userId: 7), null),
  ('follow lists', () => const FollowListPage(userId: 99, displayName: 'Maria Concepcion Santos-Villanueva'), null),
  ('fulfillment settings', () => const FulfillmentSettingsPage.profile(userId: 7), null),
  ('farm location', () => const FarmLocationPage(userId: 7), null),
];

void main() {
  setUpAll(() async {
    // The test font is square, a lot wider than a real one; measure with the
    // Roboto that ships with Flutter, which is what Android draws.
    final fonts = '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts';
    final roboto = FontLoader('Roboto');
    // Spelled as Flutter ships them: Linux tells upper from lower case.
    for (final weight in ['Regular', 'Medium', 'Bold', 'Black']) {
      roboto.addFont(File('$fonts/Roboto-$weight.ttf').readAsBytes().then(ByteData.sublistView));
    }
    await roboto.load();
  });

  setUp(() {
    AuthService.store = MemorySessionStore();
    AuthService.currentUser = _user(7);
    ApiSession.token = 'test.token';
  });
  tearDown(() => AuthService.currentUser = null);

  const only = String.fromEnvironment('SCREEN');
  for (final (device, size, textScale, language) in _devices) {
    for (final (name, build, act) in _screens) {
      if (only.isNotEmpty && !name.contains(only)) continue;
      testWidgets('$name fits a $device', (tester) async {
        AppLanguageController.instance.value = language;
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = textScale;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

        final overflows = <String>{};
        final report = FlutterError.onError;
        FlutterError.onError = (details) {
          final text = details.toString();
          if (!text.contains('overflowed by')) return report?.call(details);
          final where = RegExp(r'lib/[\w/]+\.dart:\d+').firstMatch(text)?.group(0);
          overflows.add('${RegExp(r'overflowed by [^.]*\.?\d* pixels on the \w+').firstMatch(text)?.group(0)} at $where');
        };
        try {
          await FakeApi(_routes).run(() async {
            await tester.pumpWidget(MaterialApp(theme: kuboTheme(), home: build()));
            await _settle(tester);
            await act?.call(tester);
            for (var i = 0; i < 6; i++) {
              final scrollable = find.byWidgetPredicate((w) => w is Scrollable && w.axis == Axis.vertical).hitTestable();
              if (scrollable.evaluate().isEmpty) break;
              await tester.drag(scrollable.last, Offset(0, -size.height * 0.6), warnIfMissed: false);
              await tester.pump(const Duration(milliseconds: 300));
            }
          });
          await tester.pumpWidget(const SizedBox());
          await tester.pump(const Duration(seconds: 10));
        } finally {
          FlutterError.onError = report;
        }
        expect(overflows, isEmpty);
      });
    }
  }
}
