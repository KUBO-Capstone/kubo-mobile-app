import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:frontend/features/login/services/auth_service.dart';
import 'package:frontend/features/notification/screens/notification_page.dart';
import 'package:frontend/features/profile/screens/follow_list_page.dart';
import 'package:frontend/features/profile/screens/profile_page.dart';
import 'package:frontend/features/orders/widgets/order_card.dart';
import 'package:frontend/shared/data/api_request.dart';
import 'package:frontend/shared/data/session_store.dart';

import 'support/fake_api.dart';

// The header's Following / Followers / Listings numbers, the privacy switch
// that hides the two lists, the Orders tab's Bought / Sold filter, and the
// notification toolbar layout.
void main() {
  const me = <String, dynamic>{'user_id': 7, 'first_name': 'Leonard', 'last_name': 'Cruz', 'email': 'leonard@kubo.local'};

  Map<String, dynamic> privacy({bool public = true, bool lists = true}) => {
        'public_profile': public,
        'show_bio': true,
        'show_contact_number': true,
        'show_location': true,
        'show_follow_lists': lists,
      };

  Map<String, dynamic> sellerProfile({Map<String, dynamic>? profilePrivacy}) => {
        'user_id': 99,
        'first_name': 'Maria',
        'last_name': 'Santos',
        'followers_count': 2,
        'following_count': 1,
        'is_following': false,
        'profile_privacy': profilePrivacy ?? privacy(),
      };

  List<Map<String, dynamic>> followers() => [
        {'user_id': 7, 'first_name': 'Leonard', 'last_name': 'Cruz', 'profile_photo_url': null, 'is_following': false},
        {'user_id': 12, 'first_name': 'Ana', 'last_name': 'Reyes', 'profile_photo_url': null, 'is_following': true},
      ];

  Finder headerStat(String label) => find.ancestor(of: find.text(label), matching: find.byType(InkWell)).first;

  setUp(() {
    AuthService.store = MemorySessionStore();
    AuthService.currentUser = Map<String, dynamic>.of(me);
    ApiSession.token = 'test.token';
  });

  tearDown(() async {
    await AuthService.logout();
  });

  group('Followers and Following', () {
    testWidgets("a visitor opens someone's Followers list from the header", (tester) async {
      final api = FakeApi({
        'GET /users/99/profile': (_) => sellerProfile(),
        'GET /users/99/followers': (_) => followers(),
        'GET /users/99/following': (_) => <Object>[],
      });
      await api.run(() async {
        await tester.pumpWidget(MaterialApp(home: ProfilePage.forSeller(sellerId: 99, sellerName: 'Maria Santos')));
        await tester.pumpAndSettle();
        await tester.tap(headerStat('Followers'));
        await tester.pumpAndSettle();
      });

      expect(find.byType(FollowListPage), findsOneWidget);
      expect(find.text('Ana Reyes'), findsOneWidget);
      expect(find.text('Leonard Cruz'), findsOneWidget);
      expect(find.text('2 Followers'), findsOneWidget);
    });

    testWidgets('a visitor gets a popup, not the list, when the lists are turned off', (tester) async {
      final api = FakeApi({
        'GET /users/99/profile': (_) => sellerProfile(profilePrivacy: privacy(lists: false)),
      });
      await api.run(() async {
        await tester.pumpWidget(MaterialApp(home: ProfilePage.forSeller(sellerId: 99, sellerName: 'Maria Santos')));
        await tester.pumpAndSettle();
        await tester.tap(headerStat('Following'));
        await tester.pumpAndSettle();
      });

      // A pop-up that closes by itself, not a dialog to dismiss.
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.byKey(const Key('profile-unavailable')), findsOneWidget);
      expect(find.text('List not available'), findsOneWidget);
      expect(find.text('Maria Santos turned off their following list.'), findsOneWidget);
      expect(find.byType(FollowListPage), findsNothing);
      expect(api.requests.where((request) => request.url.path.endsWith('/following')), isEmpty);
    });

    testWidgets('a private profile hides the lists too', (tester) async {
      final api = FakeApi({
        'GET /users/99/profile': (_) => sellerProfile(profilePrivacy: privacy(public: false)),
      });
      await api.run(() async {
        await tester.pumpWidget(MaterialApp(home: ProfilePage.forSeller(sellerId: 99, sellerName: 'Maria Santos')));
        await tester.pumpAndSettle();
        await tester.tap(headerStat('Followers'));
        await tester.pumpAndSettle();
      });

      expect(find.text('Maria Santos turned off their followers list.'), findsOneWidget);
    });

    testWidgets('your own lists open even with the lists turned off', (tester) async {
      final api = FakeApi({
        'GET /users/7/profile': (_) => {
              ...me,
              'followers_count': 0,
              'following_count': 1,
              'is_following': false,
              'profile_privacy': privacy(lists: false),
            },
        'GET /users/7/following': (_) => [
              {'user_id': 99, 'first_name': 'Maria', 'last_name': 'Santos', 'profile_photo_url': null, 'is_following': true},
            ],
        'GET /users/7/followers': (_) => <Object>[],
      });
      await api.run(() async {
        await tester.pumpWidget(const MaterialApp(home: ProfilePage()));
        await tester.pumpAndSettle();
        await tester.tap(headerStat('Following'));
        await tester.pumpAndSettle();
      });

      expect(find.byType(AlertDialog), findsNothing);
      expect(find.byType(FollowListPage), findsOneWidget);
      expect(find.text('Maria Santos'), findsOneWidget);
    });

    testWidgets('a refresh that fails shows the error, not the old rows', (tester) async {
      var hidden = false;
      final api = FakeApi({
        'GET /users/99/followers': (_) => hidden
            ? http.Response(
                jsonEncode({'success': false, 'message': 'Maria turned off their followers list.'}),
                403,
                headers: {'content-type': 'application/json'},
              )
            : followers(),
        'GET /users/99/following': (_) => <Object>[],
      });
      await api.run(() async {
        await tester.pumpWidget(const MaterialApp(home: FollowListPage(userId: 99, displayName: 'Maria Santos')));
        await tester.pumpAndSettle();
        expect(find.text('Ana Reyes'), findsOneWidget);

        hidden = true;
        await tester.fling(find.text('Ana Reyes'), const Offset(0, 400), 1000);
        await tester.pumpAndSettle();
      });

      expect(find.text('Ana Reyes'), findsNothing);
      expect(find.text('Maria turned off their followers list.'), findsOneWidget);
    });

    testWidgets('closing a profile opened from one tab reloads both tabs', (tester) async {
      final api = FakeApi({
        'GET /users/99/followers': (_) => followers(),
        'GET /users/99/following': (_) => <Object>[],
        'GET /users/12/profile': (_) => {
              'user_id': 12,
              'first_name': 'Ana',
              'last_name': 'Reyes',
              'followers_count': 0,
              'following_count': 0,
              'is_following': true,
              'profile_privacy': privacy(),
            },
      });
      int asked(String list) => api.requests.where((r) => r.url.path == '/api/users/99/$list').length;

      await api.run(() async {
        await tester.pumpWidget(const MaterialApp(home: FollowListPage(userId: 99, displayName: 'Maria Santos')));
        await tester.pumpAndSettle();
        // Open the Following tab once so it is built and kept, then go back.
        await tester.tap(find.widgetWithText(Tab, 'Following'));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(Tab, 'Followers'));
        await tester.pumpAndSettle();
        expect(asked('followers'), 1);
        expect(asked('following'), 1);

        await tester.tap(find.text('Ana Reyes'));
        await tester.pumpAndSettle();
        expect(find.byType(ProfilePage), findsOneWidget);
        Navigator.of(tester.element(find.byType(ProfilePage))).pop();
        await tester.pumpAndSettle();
      });

      expect(asked('followers'), 2);
      expect(asked('following'), 2);
    });
  });

  group('Orders tab', () {
    Map<String, dynamic> order(int id, {required int buyerId, required int sellerId, required String crop}) => {
          'order_id': id,
          'negotiation_id': id,
          'conversation_id': id,
          'buyer_id': buyerId,
          'seller_id': sellerId,
          'buyer_name': buyerId == 7 ? 'Leonard Cruz' : 'Ana Reyes',
          'seller_name': sellerId == 7 ? 'Leonard Cruz' : 'Maria Santos',
          'product_id': id,
          'crop_name': crop,
          'unit_measurement': 'kg',
          'quantity': 5,
          'negotiated_price': 40,
          'total_amount': 200,
          'order_status': 'pending',
          'delivery_method': 'meetup',
        };

    testWidgets('Bought and Sold narrow the list to one side of the deal', (tester) async {
      final api = FakeApi({
        'GET /users/7/profile': (_) => {...me, 'followers_count': 0, 'following_count': 0, 'is_following': false},
        'GET /orders': (_) => [
              order(1, buyerId: 7, sellerId: 99, crop: 'Mango'),
              order(2, buyerId: 12, sellerId: 7, crop: 'Rice'),
            ],
      });
      await api.run(() async {
        await tester.pumpWidget(const MaterialApp(home: ProfilePage()));
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(find.text('Orders'), 200, scrollable: find.byType(Scrollable).first);
        await tester.tap(find.text('Orders'));
        await tester.pumpAndSettle();
      });

      expect(find.byType(OrderCard), findsNWidgets(2));
      // A dropdown now, not a row of chips.
      expect(find.text('Bought'), findsNothing);

      Future<void> choose(String current, String option) async {
        await tester.tap(find.text('Show: $current'));
        await tester.pumpAndSettle();
        await tester.tap(find.text(option).last);
        await tester.pumpAndSettle();
      }

      await choose('All', 'Bought');
      expect(find.text('Show: Bought'), findsOneWidget);
      expect(find.text('Mango'), findsOneWidget);
      expect(find.text('Rice'), findsNothing);

      await choose('Bought', 'Sold');
      expect(find.text('Mango'), findsNothing);
      expect(find.text('Rice'), findsOneWidget);

      await choose('Sold', 'All');
      expect(find.byType(OrderCard), findsNWidgets(2));
    });
  });

  testWidgets('the notification filter sits on the left, Mark All as Read on the right', (tester) async {
    final api = FakeApi({'GET /notifications': (_) => <Object>[]});
    await api.run(() async {
      await tester.pumpWidget(const MaterialApp(home: NotificationPage()));
      await tester.pumpAndSettle();
    });

    final filter = tester.getCenter(find.byTooltip('Filter'));
    final markAll = tester.getCenter(find.text('Mark All as Read'));
    final width = tester.getSize(find.byType(NotificationPage)).width;
    expect(filter.dx, lessThan(width / 2));
    expect(markAll.dx, greaterThan(width / 2));
  });
}
