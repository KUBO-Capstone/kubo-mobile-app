import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/core/constants/app_colors.dart';
import 'package:frontend/core/utils/formatters.dart';
import 'package:frontend/features/chat/widgets/chat_message_bubble.dart';
import 'package:frontend/features/market/widgets/market_summary_card.dart';
import 'package:frontend/shared/data/market_service.dart';
import 'package:frontend/shared/data/message_service.dart';

// Tapping a chat message shows when it was sent; the map's price card can
// be minimized to see the map.
void main() {
  group('the time a message was sent', () {
    final now = DateTime(2026, 12, 13, 18, 30);

    test('reads like a messaging app, by how long ago', () {
      expect(messageSentLabel(DateTime(2026, 12, 13, 15, 5), now: now), 'Today 3:05 PM');
      expect(messageSentLabel(DateTime(2026, 12, 13, 0, 7), now: now), 'Today 12:07 AM');
      expect(messageSentLabel(DateTime(2026, 12, 12, 12, 0), now: now), 'Yesterday 12:00 PM');
      expect(messageSentLabel(DateTime(2026, 12, 9, 9, 41), now: now), 'Wednesday 9:41 AM');
      expect(messageSentLabel(DateTime(2026, 3, 2, 15, 5), now: now), 'Mar 2, 3:05 PM');
      expect(messageSentLabel(DateTime(2025, 3, 2, 15, 5), now: now), 'Mar 2, 2025, 3:05 PM');
      expect(messageSentLabel(null, now: now), '');
    });
  });

  group('a time left open', () {
    testWidgets('turns from Today to Yesterday at midnight, and on to the weekday', (tester) async {
      final opened = DateTime(2026, 12, 13, 23, 59);
      var now = opened;
      Future<void> pass(Duration time) async {
        now = now.add(time);
        await tester.pump(time);
      }

      await tester.pumpWidget(MaterialApp(home: MessageSentTime(DateTime(2026, 12, 13, 15, 5), now: () => now)));
      await pass(const Duration(seconds: 59));
      expect(find.text('Today 3:05 PM'), findsOneWidget);
      await pass(const Duration(seconds: 1));
      expect(find.text('Yesterday 3:05 PM'), findsOneWidget);
      await pass(const Duration(days: 1));
      expect(find.text('Sunday 3:05 PM'), findsOneWidget);
    });

    testWidgets('is right again when the app comes back the next day', (tester) async {
      var now = DateTime(2026, 12, 13, 18, 30);
      await tester.pumpWidget(MaterialApp(home: MessageSentTime(DateTime(2026, 12, 13, 15, 5), now: () => now)));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      // The phone slept: the clock moved on, the timer did not.
      now = DateTime(2026, 12, 14, 8);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(find.text('Yesterday 3:05 PM'), findsOneWidget);
    });
  });

  group('tapping a message', () {
    MessageRecord message(String id, MessageType type, {String? imageUrl}) => MessageRecord(
          id: id,
          conversationId: 4,
          senderId: 7,
          senderName: 'Ana Reyes',
          content: 'Is this still available?',
          type: type,
          sentAt: DateTime.now().subtract(const Duration(minutes: 5)),
          imageUrl: imageUrl,
        );

    // The thread's part: which bubbles are showing their time.
    Future<void> pumpThread(WidgetTester tester, List<MessageRecord> messages) async {
      final shown = <String>{};
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => ListView(
              children: [
                for (final m in messages)
                  ChatMessageBubble(
                    message: m,
                    isMine: true,
                    showTime: shown.contains(m.id),
                    onToggleTime: () => setState(() {
                      if (!shown.remove(m.id)) shown.add(m.id);
                    }),
                  ),
              ],
            ),
          ),
        ),
      ));
    }

    testWidgets('shows when it was sent, and a second tap hides it', (tester) async {
      await pumpThread(tester, [message('01A', MessageType.text)]);
      expect(find.byKey(const ValueKey('message-time-01A')), findsNothing);

      await tester.tap(find.text('Is this still available?'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('message-time-01A')), findsOneWidget);
      // Not "Today": just after midnight, five minutes ago was yesterday.
      expect(find.textContaining(RegExp(r'\d{1,2}:\d{2} [AP]M$')), findsOneWidget);

      await tester.tap(find.text('Is this still available?'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('message-time-01A')), findsNothing);
    });

    testWidgets('each message keeps its own state', (tester) async {
      await pumpThread(tester, [message('01A', MessageType.text), message('01B', MessageType.text)]);
      await tester.tap(find.text('Is this still available?').first);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('message-time-01A')), findsOneWidget);
      expect(find.byKey(const ValueKey('message-time-01B')), findsNothing);
    });

    testWidgets('a message still sending has no time to show', (tester) async {
      await pumpThread(tester, [message('${pendingMessageIdPrefix}0', MessageType.text)]);
      await tester.tap(find.text('Is this still available?'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('message-time-${pendingMessageIdPrefix}0')), findsNothing);
      expect(find.text('Sending…'), findsOneWidget);
    });
  });

  group('the price card over the map', () {
    final product = MarketProductDetail.fromJson({
      'market_product_id': 4,
      'name': 'Rice, Imported Premium',
      'classification': 'Food Products',
      'groups': ['Rice'],
      'unit_measurement': 'kg',
      'dti_srp': null,
      'as_of': '2026-12-10',
      'source': 'da-bantay-presyo',
      'nationwide_avg': 55.31,
      'change_pct': null,
      'highest_price': 60,
      'lowest_price': 48,
      'areas': <Object>[],
      'markets': <Object>[],
    });
    final area = MarketAreaPrice.fromJson({
      'region': 'Region II',
      'region_name': 'Cagayan Valley',
      'area_type': 'region',
      'province_city': '',
      'avg_price': 50,
      'lowest_price': 48,
      'highest_price': 52,
      'sample_size': 3,
      'unit_measurement': 'kg',
      'as_of': '2026-12-10',
      'source': 'da-bantay-presyo',
      'change_pct': null,
    });

    Future<void> pumpMapCard(WidgetTester tester) async {
      var collapsed = false;
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => MarketSummaryCard(
              product: product,
              area: area,
              collapsed: collapsed,
              onCollapsedChanged: (value) => setState(() => collapsed = value),
            ),
          ),
        ),
      ));
    }

    testWidgets('minimizes to the place and the product, and opens again', (tester) async {
      await pumpMapCard(tester);
      expect(find.text('Highest'), findsOneWidget);

      await tester.tap(find.byKey(const Key('market-summary-toggle')));
      await tester.pumpAndSettle();
      expect(find.text('Cagayan Valley'), findsOneWidget);
      expect(find.textContaining('Rice, Imported Premium', findRichText: true), findsOneWidget);
      expect(find.text('Highest'), findsNothing);
      expect(find.textContaining('DA Bantay Presyo'), findsNothing);

      await tester.tap(find.byKey(const Key('market-summary-toggle')));
      await tester.pumpAndSettle();
      expect(find.text('Highest'), findsOneWidget);
    });

    testWidgets('the source and date sit at the bottom, under the prices', (tester) async {
      await pumpMapCard(tester);
      final caption = tester.getRect(find.text('Retail · DA Bantay Presyo, Dec 10, 2026 · 3 markets'));
      expect(caption.top, greaterThan(tester.getRect(find.text('Highest')).bottom));
      expect(caption.top, greaterThan(tester.getRect(find.textContaining('Nationwide average')).top));
    });

    testWidgets('the dashboard card names the markets with the highest and lowest price', (tester) async {
      Map<String, Object?> place(String type, String name, double low, double high) => {
            'region': 'Region III',
            'region_name': 'Central Luzon',
            'area_type': type,
            'province_city': name,
            'avg_price': type == 'region' ? 48.3 : low,
            'lowest_price': low,
            'highest_price': high,
            'sample_size': type == 'region' ? 2 : 1,
            'as_of': '2026-12-11',
            'source': 'da-bantay-presyo',
          };
      final rice = MarketProductDetail.fromJson({
        'market_product_id': 2,
        'name': 'Rice (well-milled)',
        'unit_measurement': 'kg',
        'source': 'da-bantay-presyo',
        'nationwide_avg': 50.82,
        'series': [
          {'source': 'psa-openstat', 'price_type': 'retail', 'dataset': '0042M4ARN01', 'national_avg': 55.61, 'as_of': '2026-11-01'},
        ],
        'areas': [place('region', '', 33, 58)],
        'markets': [place('market', 'Gerona Public Market', 33, 33), place('market', 'Hagonoy Public Market', 58, 58)],
      });
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: MarketSummaryCard(product: rice))));
      expect(find.text('₱33'), findsOneWidget);
      expect(find.text('Gerona Public Market\nRegion III'), findsOneWidget);
      expect(find.text('₱58'), findsOneWidget);
      expect(find.text('Hagonoy Public Market\nRegion III'), findsOneWidget);
      // The average is OpenSTAT's, the two markets are DA's.
      expect(find.text('Retail · PSA OpenSTAT, Nov 2026'), findsOneWidget);
      expect(find.textContaining('market prices from DA Bantay Presyo'), findsOneWidget);
      expect(tester.widget<Icon>(find.byIcon(Icons.arrow_drop_down)).color, AppColors.green);
      expect(tester.widget<Icon>(find.byIcon(Icons.arrow_drop_up)).color, Colors.redAccent);
    });

    testWidgets('the dashboard card cannot be minimized', (tester) async {
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: MarketSummaryCard(product: product))));
      expect(find.byKey(const Key('market-summary-toggle')), findsNothing);
      expect(find.text('Highest'), findsOneWidget);
    });
  });
}
