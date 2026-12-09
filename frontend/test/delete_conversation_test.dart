import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/features/chat/widgets/messages_view.dart';
import 'package:frontend/features/login/services/auth_service.dart';
import 'package:frontend/shared/data/session_store.dart';

import 'support/fake_api.dart';

// Deleting a chat from the inbox: swipe left (or long-press), confirm, and
// the row goes; the server is asked to hide it for this user only.

Map<String, dynamic> _thread(int id, String sellerName) => {
      'conversation_id': id,
      'buyer_id': 7,
      'seller_id': 90 + id,
      'buyer_name': 'Juan Dela Cruz',
      'seller_name': sellerName,
      'product_id': 8,
      'crop_name': 'Calamansi',
      'base_price': 80,
      'unit_measurement': 'kg',
      'product_status': 'available',
      'allows_meetup': true,
      'allows_delivery': true,
      'seller_location': 'Lipa',
      'is_unread': false,
      'last_message': 'Is this still available?',
      'last_message_at': '2026-12-01T02:00:00.000Z',
    };

void main() {
  setUp(() {
    AuthService.store = MemorySessionStore();
    AuthService.currentUser = <String, dynamic>{'user_id': 7, 'first_name': 'Juan', 'last_name': 'Dela Cruz'};
  });
  tearDown(() => AuthService.currentUser = null);

  FakeApi inbox() => FakeApi({
        'GET /conversations': (_) => [_thread(4, 'Maria Santos'), _thread(5, 'Pedro Reyes')],
        'DELETE /conversations/4': (_) => {'conversation_id': 4, 'deleted': true},
      });

  Iterable<String> deletes(FakeApi api) =>
      api.requests.where((r) => r.method == 'DELETE').map((r) => r.url.path);

  testWidgets('swipe left, confirm: the chat leaves the inbox', (tester) async {
    final api = inbox();
    await api.run(() async {
      await tester.pumpWidget(const MaterialApp(home: Scaffold(body: MessagesView())));
      await tester.pumpAndSettle();

      await tester.drag(find.text('Maria Santos'), const Offset(-500, 0));
      await tester.pumpAndSettle();
      // It asks first, and says the other person keeps the chat.
      expect(find.text('Delete this chat?'), findsOneWidget);
      expect(find.textContaining('Maria Santos will still see them'), findsOneWidget);

      await tester.tap(find.widgetWithText(TextButton, 'Delete'));
      await tester.pumpAndSettle();
    });

    expect(find.text('Maria Santos'), findsNothing);
    expect(find.text('Pedro Reyes'), findsOneWidget);
    expect(find.text('Chat deleted'), findsOneWidget);
    expect(deletes(api), ['/api/conversations/4']);
  });

  testWidgets('Cancel puts the row back and deletes nothing', (tester) async {
    final api = inbox();
    await api.run(() async {
      await tester.pumpWidget(const MaterialApp(home: Scaffold(body: MessagesView())));
      await tester.pumpAndSettle();

      await tester.drag(find.text('Maria Santos'), const Offset(-500, 0));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
    });

    expect(find.text('Maria Santos'), findsOneWidget);
    expect(deletes(api), isEmpty);
  });

  testWidgets('long-press offers the same delete', (tester) async {
    final api = inbox();
    await api.run(() async {
      await tester.pumpWidget(const MaterialApp(home: Scaffold(body: MessagesView())));
      await tester.pumpAndSettle();

      await tester.longPress(find.text('Maria Santos'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, 'Delete'));
      await tester.pumpAndSettle();
    });

    expect(find.text('Maria Santos'), findsNothing);
    expect(deletes(api), ['/api/conversations/4']);
  });
}
