import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/core/utils/name_format.dart';
import 'package:frontend/core/utils/offer_price_check.dart';
import 'package:frontend/core/utils/password_policy.dart';
import 'package:frontend/features/chat/widgets/chat_message_bubble.dart';
import 'package:frontend/features/chat/widgets/chat_product_header.dart';
import 'package:frontend/features/listing/widgets/fulfillment_picker.dart';
import 'package:frontend/features/listing/widgets/make_offer_dialog.dart';
import 'package:frontend/features/login/services/auth_service.dart';
import 'package:frontend/features/notification/providers/notification_provider.dart';
import 'package:frontend/features/notification/services/notification_router.dart';
import 'package:frontend/features/orders/screens/order_page.dart';
import 'package:frontend/features/search/providers/search_page_controller.dart';
import 'package:frontend/shared/data/message_service.dart';
import 'package:frontend/shared/data/negotiation_service.dart';
import 'package:frontend/shared/data/session_store.dart';
import 'package:frontend/shared/data/synthetic_records.dart';
import 'package:frontend/shared/widgets/kubo_page_route.dart';
import 'package:frontend/shared/widgets/kubo_password_checklist.dart';
import 'package:frontend/shared/widgets/kubo_top_banner.dart';
import 'package:frontend/shared/widgets/kubo_undo_snackbar.dart';

import 'support/fake_api.dart';

// Fixes from the usability round: names, passwords, offers, withdrawals,
// notifications, back navigation and Undo.

void main() {
  setUp(() => AuthService.store = MemorySessionStore());
  tearDown(() {
    AuthService.currentUser = null;
    NotificationRouter.clearPending();
  });

  group('names', () {
    test('all-lowercase and all-uppercase names are title-cased', () {
      expect(normalizeNameCase('juan dela cruz'), 'Juan Dela Cruz');
      expect(normalizeNameCase('JUAN DELA CRUZ'), 'Juan Dela Cruz');
      expect(normalizeNameCase('  maria   clara '), 'Maria Clara');
    });

    test('a name typed in mixed case is kept as typed', () {
      expect(normalizeNameCase('McArthur'), 'McArthur');
      expect(normalizeNameCase('de Leon'), 'de Leon');
    });

    test('an accent typed as its own character stays with its letter', () {
      // "renée" with the accent as U+0301; hyphens and apostrophes still
      // start a new word.
      expect(normalizeNameCase("renée o'brien-smith"), "Renée O'Brien-Smith");
    });
  });

  group('passwords', () {
    test('every rule has to be met', () {
      expect(PasswordPolicy.isStrong('Abcdefg1!'), isTrue);
      expect(PasswordPolicy.isStrong('abcdefg1!'), isFalse, reason: 'no uppercase');
      expect(PasswordPolicy.isStrong('ABCDEFG1!'), isFalse, reason: 'no lowercase');
      expect(PasswordPolicy.isStrong('Abcdefgh!'), isFalse, reason: 'no number');
      expect(PasswordPolicy.isStrong('Abcdefg12'), isFalse, reason: 'no special character');
      expect(PasswordPolicy.isStrong('Ab1!'), isFalse, reason: 'too short');
    });

    testWidgets('the checklist ticks rules off as the password is typed', (tester) async {
      final semantics = tester.ensureSemantics();
      final controller = TextEditingController();
      addTearDown(controller.dispose);
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(body: KuboPasswordChecklist(controller: controller)),
      ));
      expect(find.byIcon(Icons.check_circle), findsNothing);
      expect(find.byIcon(Icons.radio_button_unchecked), findsNWidgets(5));

      controller.text = 'abc';
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('A lowercase letter (a-z), done'), findsOneWidget);
      expect(find.bySemanticsLabel('An uppercase letter (A-Z), not yet'), findsOneWidget);

      controller.text = 'Abcdefg1!';
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.check_circle), findsNWidgets(5));
      semantics.dispose();
    });
  });

  group('offer price warning', () {
    test('far below or above the asking price warns; close to it does not', () {
      expect(
        offerPriceWarning(price: 60, asking: 100, unit: 'kg'),
        'This is 40% below the asking price of PHP 100 / kg. The seller may decline it.',
      );
      expect(
        offerPriceWarning(price: 140, asking: 100, unit: 'kg'),
        'This is 40% above the asking price of PHP 100 / kg. Check the amount before sending.',
      );
      expect(offerPriceWarning(price: 75, asking: 100, unit: 'kg'), isNull);
      expect(offerPriceWarning(price: 130, asking: 100, unit: 'kg'), isNull);
    });

    test('the market price is checked too, and the thresholds can be changed', () {
      expect(
        offerPriceWarning(price: 90, asking: 100, market: 50, unit: 'kg'),
        'This is 80% above the market price of PHP 50 / kg. Check the amount before sending.',
      );
      expect(
        offerPriceWarning(
          price: 85,
          asking: 100,
          unit: 'kg',
          thresholds: const OfferPriceThresholds(belowPercent: 10, abovePercent: 10),
        ),
        startsWith('This is 15% below'),
      );
    });

    test('a market price in another unit is not compared', () {
      expect(offerPriceWarning(price: 90, asking: 100, market: 50, marketUnit: 'piece', unit: 'kg'), isNull);
      expect(
        offerPriceWarning(price: 90, asking: 100, market: 50, marketUnit: 'kg', unit: 'kg'),
        startsWith('This is 80% above the market price'),
      );
      // The asking price is still checked.
      expect(offerPriceWarning(price: 40, asking: 100, market: 50, marketUnit: 'piece', unit: 'kg'), startsWith('This is 60% below'));
    });

    test('a seller countering is told about their own asking price', () {
      expect(
        offerPriceWarning(price: 50, asking: 100, unit: 'kg', askingIsMine: true),
        'This is 50% below your asking price of PHP 100 / kg.',
      );
    });
  });

  group('the offer form', () {
    final listing = SyntheticListingRecord.fromJson({
      'product_id': 9,
      'seller_id': 3,
      'crop_name': 'Tomatoes',
      'base_price': 80,
      'unit_measurement': 'kg',
      'available_quantity': 50,
      'status': 'available',
      'seller_name': 'Grower One',
      'location_label': 'BAGUIO CITY',
      'region_label': 'CAR',
      'images': <String>[],
    });

    Future<FakeApi> openSheet(WidgetTester tester) async {
      AuthService.currentUser = <String, dynamic>{
        'user_id': 7,
        'contact_number': '09171234567',
        'preferred_address_id': 1,
      };
      final api = FakeApi({
        'GET /products/9/fulfillment': (_) => {
              'seller_id': 3,
              'product_id': 9,
              'centers': <Object>[],
              'couriers': [
                {'name': 'Lalamove', 'supported': true},
                {'name': 'Grab Express', 'supported': true},
              ],
            },
      });
      await api.run(() async {
        await tester.pumpWidget(MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showMakeOfferDialog(context, listing),
                child: const Text('Open'),
              ),
            ),
          ),
        ));
        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();
      });
      return api;
    }

    testWidgets('an offer without a pickup or delivery option is not sent', (tester) async {
      final api = await openSheet(tester);
      await tester.enterText(find.byType(TextField).first, '80');
      await tester.pump();

      await tester.tap(find.text('Make Offer'));
      await tester.pumpAndSettle();

      // Said in red where the choice is, and scrolled into view.
      expect(find.text('Please select a pickup or delivery option.').hitTestable(), findsOneWidget);
      expect(api.requests.where((r) => r.method == 'POST'), isEmpty);
    });

    testWidgets('every missing field is marked at once', (tester) async {
      await openSheet(tester);
      await tester.tap(find.text('Make Offer'));
      await tester.pumpAndSettle();

      expect(find.text('Enter your price per kg.'), findsOneWidget);
      expect(find.text('Please select a pickup or delivery option.'), findsOneWidget);
    });

    testWidgets('a price far from the asking price warns but does not block', (tester) async {
      await openSheet(tester);
      await tester.enterText(find.byType(TextField).first, '40');
      await tester.pump();

      expect(find.byType(PriceWarningNote), findsOneWidget);
      expect(find.textContaining('50% below the asking price'), findsOneWidget);
      // Only an error stops the offer; the warning is not one.
      final field = tester.widget<TextField>(find.byType(TextField).first);
      expect(field.decoration?.errorText, isNull);
    });
  });

  group('pickup and delivery choice', () {
    test('says what is still missing', () {
      expect(fulfillmentError(null), 'Please select a pickup or delivery option.');
      expect(fulfillmentError(const OfferFulfillment.pickup(centerId: 0)), 'Please select a bagsakan center for pickup.');
      expect(fulfillmentError(const OfferFulfillment.courier(courierName: '')), 'Please select a courier.');
      expect(fulfillmentError(const OfferFulfillment.courier(courierName: 'Lalamove')), isNull);
    });
  });

  group('withdrawing an offer', () {
    ConversationRecord thread({required List<Map<String, Object?>> history, int used = 0, int? limit = 2}) =>
        ConversationRecord.fromJson({
          'conversation_id': 4,
          'buyer_id': 7,
          'seller_id': 3,
          'product_id': 9,
          'negotiation_id': 5,
          'negotiation_status': 'pending',
          'my_withdrawals_used': used,
          'withdrawal_limit': limit,
          'offer_history': history,
        });

    Map<String, Object?> step(int id, String role, num price, String status) => {
          'offer_id': id,
          'negotiation_id': 5,
          'actor_role': role,
          'offered_price': price,
          'offered_quantity': 10,
          'status': status,
        };

    test('withdrawing a counter puts the offer it replaced back', () {
      final record = thread(history: [
        step(1, 'buyer', 50, 'superseded'),
        step(2, 'seller', 70, 'superseded'),
        step(3, 'buyer', 60, 'active'),
      ]);
      expect(record.offerBeforeCurrent?.offerId, 2);
      expect(record.offerBeforeCurrent?.price, 70);
      expect(record.statusOfOffer(3), OfferStepStatus.active);
      expect(record.statusOfOffer(99), isNull);
    });

    test('withdrawing the first offer closes the negotiation', () {
      final record = thread(history: [step(1, 'buyer', 50, 'active')]);
      expect(record.offerBeforeCurrent, isNull);
    });

    test('counts the withdrawals left on the listing', () {
      expect(thread(history: const [], used: 1).withdrawalsLeft, 1);
      expect(thread(history: const [], used: 2).withdrawalsLeft, 0);
    });

    test('names the offer on the table, for an accept or withdrawal to confirm', () {
      expect(thread(history: [step(1, 'buyer', 50, 'superseded'), step(2, 'seller', 70, 'active')]).activeOfferId, 2);
      expect(thread(history: const []).activeOfferId, isNull, reason: 'an offer from before the history');
    });

    testWidgets('accepting sends the offer the dialog showed', (tester) async {
      final record = ConversationRecord.fromJson({
        'conversation_id': 4,
        'buyer_id': 7,
        'seller_id': 3,
        'product_id': 9,
        'crop_name': 'Tomatoes',
        'unit_measurement': 'kg',
        'base_price': 80,
        'product_status': 'available',
        'negotiation_id': 5,
        'negotiation_status': 'pending',
        'offered_price': 60,
        'offered_quantity': 10,
        'offer_history': [step(1, 'buyer', 60, 'active')],
      });
      final sent = <(NegotiationAction, int?)>[];
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: ChatProductHeader(
            conversation: record,
            userId: 3,
            busy: false,
            onMakeOffer: () {},
            onRespond: (action, {price, quantity, fulfillment, reason, offerId}) => sent.add((action, offerId)),
            onPlaceOrder: () {},
            onOpenOrder: (_) {},
          ),
        ),
      ));
      await tester.tap(find.text('Accept'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Accept Offer'));
      await tester.pumpAndSettle();
      expect(sent, [(NegotiationAction.accept, 1)]);
    });

    testWidgets('a withdrawn offer stays in the chat, labelled', (tester) async {
      final message = MessageRecord(
        id: '1',
        conversationId: 4,
        senderId: 3,
        senderName: 'Grower One',
        content: '',
        type: MessageType.counter,
        sentAt: DateTime(2026, 11, 1),
        negotiationId: 5,
        offerPrice: 70,
        offerQuantity: 10,
      );
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: ChatMessageBubble(message: message, isMine: true, outcome: OfferStepStatus.withdrawn),
        ),
      ));
      expect(find.text('Counter Offer'), findsOneWidget);
      expect(find.text('Withdrawn'), findsOneWidget);
      expect(tester.widget<Text>(find.text('PHP 70 × 10')).style?.decoration, TextDecoration.lineThrough);
    });
  });

  group('notifications', () {
    test('only targets the app can open are read', () {
      expect(NotificationTarget.fromJson({'type': 'order', 'order_id': 12}), isNotNull);
      expect(NotificationTarget.fromJson({'type': 'order'}), isNull, reason: 'no order to open');
      expect(NotificationTarget.fromJson({'type': 'message', 'conversation_id': 4})?.opensOrder, isFalse);
      expect(NotificationTarget.fromJson({'type': 'review', 'order_id': 12})?.opensOrder, isTrue);
      expect(NotificationTarget.fromJson(null), isNull);
    });

    testWidgets('an order update opens that order', (tester) async {
      AuthService.currentUser = <String, dynamic>{'user_id': 7, 'needs_legal_acceptance': false};
      final navigatorKey = GlobalKey<NavigatorState>();
      final api = FakeApi();
      await api.run(() async {
        await tester.pumpWidget(MaterialApp(navigatorKey: navigatorKey, home: const SizedBox()));
        NotificationRouter.open(
          const NotificationTarget(type: NotificationTargetType.order, orderId: 12),
          navigator: navigatorKey.currentState,
        );
        await tester.pumpAndSettle();
      });
      expect(find.byType(OrderPage), findsOneWidget);
      expect(tester.widget<OrderPage>(find.byType(OrderPage)).orderId, 12);
    });

    testWidgets('signed out, the target waits for the login and opens after it', (tester) async {
      final navigatorKey = GlobalKey<NavigatorState>();
      const target = NotificationTarget(type: NotificationTargetType.order, orderId: 12);
      final api = FakeApi();
      await api.run(() async {
        await tester.pumpWidget(MaterialApp(
          navigatorKey: navigatorKey,
          routes: {'/login': (_) => const Text('Login screen')},
          home: const SizedBox(),
        ));
        NotificationRouter.loginRouteName = '/login';
        NotificationRouter.open(target, navigator: navigatorKey.currentState);
        await tester.pumpAndSettle();
        expect(find.text('Login screen'), findsOneWidget);
        expect(NotificationRouter.pending, target);

        // Signing in lands on the shell, which opens what was waiting.
        AuthService.currentUser = <String, dynamic>{'user_id': 7, 'needs_legal_acceptance': false};
        expect(NotificationRouter.openPending(navigatorKey.currentState!), isTrue);
        await tester.pumpAndSettle();
      });
      expect(find.byType(OrderPage), findsOneWidget);
      expect(NotificationRouter.pending, isNull);
    });
  });

  group('back navigation', () {
    testWidgets('a page hands back its result however it is left, iOS swipe included', (tester) async {
      bool? result;
      final navigatorKey = GlobalKey<NavigatorState>();
      await tester.pumpWidget(MaterialApp(
        navigatorKey: navigatorKey,
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              result = await Navigator.of(context).push<bool>(
                KuboPageRoute<bool>(
                  builder: (_) => KuboResultOnPop<bool>(result: () => true, child: const Text('Changed page')),
                ),
              );
            },
            child: const Text('Open'),
          ),
        ),
      ));
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      expect(find.text('Changed page'), findsOneWidget);

      // The iOS edge swipe and the Android back gesture end in a bare pop.
      navigatorKey.currentState!.pop();
      await tester.pumpAndSettle();
      expect(result, isTrue);
    });
  });

  group('undo', () {
    testWidgets('Undo puts back what was removed, for a few seconds', (tester) async {
      final items = <String>['Tomatoes'];
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => Column(
              children: [
                for (final item in items) Text(item),
                TextButton(
                  onPressed: () {
                    final removed = items.removeAt(0);
                    setState(() {});
                    showUndoSnackBar(
                      context,
                      message: '$removed removed',
                      onUndo: () => setState(() => items.insert(0, removed)),
                    );
                  },
                  child: const Text('Remove'),
                ),
              ],
            ),
          ),
        ),
      ));
      await tester.tap(find.text('Remove'));
      await tester.pumpAndSettle();
      expect(find.text('Tomatoes'), findsNothing);
      expect(find.text('Tomatoes removed'), findsOneWidget);

      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(find.text('Tomatoes'), findsOneWidget);
    });

    testWidgets('the Undo goes away on its own', (tester) async {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showUndoSnackBar(context, message: 'Photo removed', onUndo: () {}),
              child: const Text('Remove'),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('Remove'));
      await tester.pumpAndSettle();
      expect(find.text('Photo removed'), findsOneWidget);

      await tester.pump(kuboUndoDuration + const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(find.text('Photo removed'), findsNothing);
    });

    testWidgets('a second removal replaces the first Undo at once', (tester) async {
      late ScaffoldFeatureController<SnackBar, SnackBarClosedReason> first;
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => Column(
              children: [
                TextButton(
                  onPressed: () => first = showUndoSnackBar(context, message: 'Photo 1 removed', onUndo: () {}),
                  child: const Text('Remove 1'),
                ),
                TextButton(
                  onPressed: () => showUndoSnackBar(context, message: 'Photo 2 removed', onUndo: () {}),
                  child: const Text('Remove 2'),
                ),
              ],
            ),
          ),
        ),
      ));
      await tester.tap(find.text('Remove 1'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Remove 2'));
      await tester.pump();
      // Not after the first has slid away: straight away.
      expect(find.text('Photo 1 removed'), findsNothing);
      expect(find.text('Photo 2 removed'), findsOneWidget);
      expect(await first.closed, SnackBarClosedReason.remove);
      await tester.pumpAndSettle();
    });

    test('Undo of a recent search keeps a newer one typed in another case', () {
      final controller = SearchPageController();
      addTearDown(controller.dispose);
      controller.submitSearch('Tomato');
      final index = controller.removeRecentSearch('Tomato');
      controller.submitSearch('tomato');
      controller.restoreRecentSearch('Tomato', index!);
      expect(controller.recentSearches, ['tomato']);
    });
  });

  group('top banner', () {
    testWidgets("shows on the app navigator's overlay, which is not above the navigator", (tester) async {
      final navigatorKey = GlobalKey<NavigatorState>();
      await tester.pumpWidget(MaterialApp(navigatorKey: navigatorKey, home: const SizedBox()));
      // Why the app passes the overlay rather than its navigator's context.
      expect(Overlay.maybeOf(navigatorKey.currentContext!, rootOverlay: true), isNull);

      final opened = <int>[];
      void show(int conversationId) => KuboTopBanner.showOn(
            navigatorKey.currentState!.overlay!,
            title: 'Juan Dela Cruz',
            message: 'Hello',
            actionLabel: 'View',
            onAction: () => opened.add(conversationId),
            destination: conversationId,
          );
      show(4);
      await tester.pumpAndSettle();
      expect(find.text('Hello'), findsOneWidget);

      // The same words from another thread replace it, so View opens that one.
      show(8);
      await tester.pumpAndSettle();
      expect(find.text('Hello'), findsOneWidget);
      await tester.tap(find.text('View'));
      await tester.pumpAndSettle();
      expect(opened, [8]);
      expect(find.text('Hello'), findsNothing);
    });
  });
}
