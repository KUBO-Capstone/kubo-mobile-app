import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../l10n/l10n.dart';
import '../../../shared/data/chat_socket.dart';
import '../../../shared/data/message_service.dart';
import '../../login/services/auth_service.dart';

/// Loads the signed-in user's inbox: one row per buyer/seller/listing thread.
///
/// Reloads quietly whenever [ChatSocket] pushes a message (previews, order
/// and unread counts all live server-side) and after every reconnect.
class MessagesController extends ChangeNotifier {
  MessagesController({MessageService? service}) : _service = service ?? MessageService() {
    _pushes = ChatSocket.messages.listen((_) => load(silent: true));
    _connects = ChatSocket.connects.listen((_) => load(silent: true));
  }

  final MessageService _service;
  late final StreamSubscription<MessageRecord> _pushes;
  late final StreamSubscription<void> _connects;
  bool _disposed = false;

  List<ConversationRecord> conversations = const [];
  bool isLoading = false;
  String? errorMessage;

  int? get userId => AuthService.currentUserId;

  /// Threads with something the user has not seen yet.
  int get unreadThreadCount => conversations.where((c) => c.isUnread).length;

  /// [silent] skips the loading flag and keeps the last good inbox on a
  /// failed background reload.
  Future<void> load({bool silent = false}) async {
    final id = userId;
    if (id == null) {
      if (silent) return;
      errorMessage = tr('Log in to see your messages.');
      notifyListeners();
      return;
    }
    if (!silent) {
      isLoading = true;
      errorMessage = null;
      notifyListeners();
    }
    final generation = _generation;
    try {
      final fetched = await _service.fetchConversations();
      // A delete went through meanwhile; this list may still have the thread.
      if (generation != _generation) return;
      conversations = fetched;
      errorMessage = null;
    } catch (error) {
      if (!silent) errorMessage = error.toString().replaceFirst('Exception: ', '');
    } finally {
      isLoading = false;
      if (!_disposed) notifyListeners();
    }
  }

  /// Bumped when a delete starts and when it ends, so an inbox fetched
  /// before the delete reached the server cannot put the thread back.
  int _generation = 0;

  /// Deletes [thread] for this user (a soft delete; see
  /// [MessageService.deleteConversation]). It leaves the list at once and
  /// goes back where it was if the server says no; the error is rethrown
  /// for the screen to show.
  Future<void> delete(ConversationRecord thread) async {
    final index = conversations.indexWhere((c) => c.id == thread.id);
    conversations = [for (final c in conversations) if (c.id != thread.id) c];
    _generation++;
    notifyListeners();
    try {
      await _service.deleteConversation(conversationId: thread.id);
    } catch (_) {
      if (_disposed) rethrow;
      // Only this thread goes back, into the list as it is now: other
      // deletes and newer previews stay. Unless a reload already has it.
      if (!conversations.any((c) => c.id == thread.id)) {
        final at = index < 0 ? 0 : index.clamp(0, conversations.length);
        conversations = [...conversations]..insert(at, thread);
        notifyListeners();
      }
      rethrow;
    }
    _generation++;
    // The server's inbox now leaves it out (until a newer message, which
    // brings it back), and may have changed meanwhile.
    if (!_disposed) unawaited(load(silent: true));
  }

  @override
  void dispose() {
    _disposed = true;
    _pushes.cancel();
    _connects.cancel();
    _service.dispose();
    super.dispose();
  }
}
