import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/features/chat/providers/chat_controller.dart';
import 'package:frontend/features/login/services/auth_service.dart';
import 'package:frontend/shared/data/api_request.dart';
import 'package:frontend/shared/data/session_store.dart';

import 'support/fake_api.dart';

// A typed message shows in the thread before the server has answered.
void main() {
  const me = <String, dynamic>{'user_id': 7, 'first_name': 'Ana', 'last_name': 'Reyes', 'email': 'ana@kubo.local'};

  Map<String, dynamic> stored(String id, String content) => {
        'message_id': id,
        'conversation_id': 4,
        'sender_id': 7,
        'sender_name': 'Ana Reyes',
        'content': content,
        'message_type': 'text',
        'sent_at': '2026-12-13T02:00:00.000Z',
      };

  setUp(() {
    AuthService.store = MemorySessionStore();
    AuthService.currentUser = Map<String, dynamic>.of(me);
    ApiSession.token = 'test.token';
  });
  tearDown(() async => AuthService.logout());

  test('the message shows at once as sending, then as the server stored it', () async {
    final answer = Completer<void>();
    final api = FakeApi({
      'POST /conversations/4/messages': (_) async {
        await answer.future;
        return stored('01JF0000000000000000000001', 'Is this still available?');
      },
    });

    await api.run(() async {
      final chat = ChatController(conversationId: 4);
      final sending = chat.send('  Is this still available?  ');

      expect(chat.messages, hasLength(1));
      expect(chat.messages.single.isPending, isTrue);
      expect(chat.messages.single.content, 'Is this still available?');
      expect(chat.messages.single.senderName, 'Ana Reyes');

      answer.complete();
      expect(await sending, isNull);
      expect(chat.messages.single.id, '01JF0000000000000000000001');
      expect(chat.messages.single.isPending, isFalse);
      chat.dispose();
    });
  });

  test('the socket echo arriving first replaces the sending copy, with no duplicate', () async {
    final answer = Completer<void>();
    final api = FakeApi({
      'POST /conversations/4/messages': (_) async {
        await answer.future;
        return stored('01JF0000000000000000000002', 'On my way');
      },
      // A reload lands with the stored message before the REST answer does.
      'GET /conversations/4': (_) => {'conversation_id': 4, 'buyer_id': 7, 'seller_id': 99, 'product_id': 8},
      'GET /conversations/4/messages': (_) => [stored('01JF0000000000000000000002', 'On my way')],
    });

    await api.run(() async {
      final chat = ChatController(conversationId: 4);
      final sending = chat.send('On my way');
      await chat.refresh(silent: true);
      expect(chat.errorMessage, isNull);
      expect(chat.messages.where((m) => m.content == 'On my way'), hasLength(1));
      expect(chat.messages.single.isPending, isFalse);

      answer.complete();
      await sending;
      expect(chat.messages, hasLength(1));
      chat.dispose();
    });
  });

  test('a failed send takes the message back out', () async {
    final api = FakeApi({
      'POST /conversations/4/messages': (_) => FakeApi.refused(403, 'You can no longer message this user.'),
    });

    await api.run(() async {
      final chat = ChatController(conversationId: 4);
      final error = await chat.send('Hello');
      expect(error, 'You can no longer message this user.');
      expect(chat.messages, isEmpty);
      chat.dispose();
    });
  });
}
