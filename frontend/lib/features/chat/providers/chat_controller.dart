import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../../../core/utils/media_files.dart';
import '../../../l10n/l10n.dart';
import '../../../shared/data/chat_socket.dart';
import '../../../shared/data/message_service.dart';
import '../../../shared/data/negotiation_service.dart';
import '../../login/services/auth_service.dart';
import '../../shell/providers/app_shell_controller.dart';

/// State for one conversation thread: the header (listing, parties, current
/// offer), the messages, and the offer actions.
///
/// New messages arrive over [ChatSocket]. Whenever the socket (re)connects,
/// the thread fetches only the messages after the newest one it has, so
/// nothing sent while the phone was offline goes missing.
class ChatController extends ChangeNotifier {
  ChatController({
    required this.conversationId,
    MessageService? messages,
    NegotiationService? negotiations,
  })  : _messages = messages ?? MessageService(),
        _negotiations = negotiations ?? NegotiationService();

  final int conversationId;
  final MessageService _messages;
  final NegotiationService _negotiations;

  ConversationRecord? conversation;
  List<MessageRecord> messages = const [];
  bool isLoading = true;
  bool isSending = false;

  /// True while an accept / decline / counter request is in flight.
  bool isOfferBusy = false;
  String? errorMessage;

  StreamSubscription<MessageRecord>? _pushes;
  StreamSubscription<void>? _connects;
  String? _lastMessageId;
  bool _disposed = false;

  int? get userId => AuthService.currentUserId;

  /// The other person in the thread, from the signed-in user's side.
  String get counterpartyName {
    final id = userId;
    final thread = conversation;
    if (id == null || thread == null) return '';
    return thread.counterpartyName(id);
  }

  /// Deletes this thread for the signed-in user (a soft delete; see
  /// [MessageService.deleteConversation]). Throws when the server refuses.
  Future<void> deleteForMe() => _messages.deleteConversation(conversationId: conversationId);

  Future<void> start() async {
    // Subscribe before the first fetch so a push that lands mid-load is kept.
    _pushes ??= ChatSocket.messages
        .where((m) => m.conversationId == conversationId)
        .listen((m) => _receive([m]));
    _connects ??= ChatSocket.connects.listen((_) => _catchUp());
    await refresh();
  }

  /// Merges [incoming] into the thread by id. The sender gets the same
  /// message twice (REST response and socket echo), so ids are deduplicated.
  /// Returns the messages that were actually new.
  List<MessageRecord> _merge(Iterable<MessageRecord> incoming) {
    final known = {for (final m in messages) m.id};
    final fresh = incoming.where((m) => known.add(m.id)).toList();
    if (fresh.isEmpty) return fresh;
    var current = messages;
    // The socket echo of a message still shown as sending can land before
    // the REST answer; it takes the place of the pending copy.
    for (final m in fresh.where((m) => m.type == MessageType.text)) {
      final copy = current.indexWhere((p) => p.isPending && p.senderId == m.senderId && p.content == m.content);
      if (copy >= 0) current = [...current]..removeAt(copy);
    }
    messages = [...current, ...fresh]..sort((a, b) => a.id.compareTo(b.id));
    // The catch-up cursor is the newest message the server has confirmed.
    final confirmed = messages.where((m) => !m.isPending);
    _lastMessageId = confirmed.isEmpty ? null : confirmed.last.id;
    return fresh;
  }

  int _pendingCount = 0;

  void _dropPending(MessageRecord pending) {
    if (messages.any((m) => m.id == pending.id)) {
      messages = [for (final m in messages) if (m.id != pending.id) m];
    }
  }

  /// Applies pushed or caught-up messages: marks the other party's lines
  /// read, and reloads the header when an offer or order event moved the deal.
  Future<void> _receive(List<MessageRecord> incoming) async {
    final id = userId;
    if (_disposed || id == null) return;
    final fresh = _merge(incoming);
    if (fresh.isEmpty) return;
    notifyListeners();
    // The thread is on screen, so anything new from the other party is read.
    if (fresh.any((m) => !m.isMine(id))) {
      unawaited(_messages.markRead(conversationId: conversationId).catchError((_) {}));
    }
    if (fresh.any((m) => !m.type.isChat)) {
      // An accepted or cancelled deal changes what is left on the listing.
      AppShellController.instance.notifyListingsChanged();
      try {
        conversation = await _messages.fetchConversation(conversationId: conversationId);
        if (!_disposed) notifyListeners();
      } catch (_) {
        // The header catches up on the next refresh.
      }
    }
  }

  /// Fetches whatever was sent while the socket was down.
  Future<void> _catchUp() async {
    final lastId = _lastMessageId;
    // Nothing loaded yet: the initial refresh() covers it.
    if (lastId == null) {
      if (conversation != null) await refresh(silent: true);
      return;
    }
    try {
      await _receive(await _messages.fetchMessages(conversationId: conversationId, afterId: lastId));
    } catch (_) {
      // Still offline; the next reconnect tries again.
    }
  }

  /// Reloads the header and messages. [silent] skips the loading flag so a
  /// background reload never flickers the screen.
  Future<void> refresh({bool silent = false}) async {
    final id = userId;
    if (id == null) {
      errorMessage = tr('Log in to view messages.');
      isLoading = false;
      notifyListeners();
      return;
    }
    if (!silent) {
      isLoading = true;
      notifyListeners();
    }
    try {
      final results = await Future.wait<Object>([
        _messages.fetchConversation(conversationId: conversationId),
        _messages.fetchMessages(conversationId: conversationId),
      ]);
      if (_disposed) return;
      conversation = results[0] as ConversationRecord;
      // Merged, not replaced: a push may have landed while this was in flight.
      final fresh = _merge(results[1] as List<MessageRecord>);
      errorMessage = null;
      // Anything the other party sent is on screen now; clear the inbox dot.
      if (conversation!.isUnread || fresh.any((m) => !m.isMine(id))) {
        unawaited(_messages.markRead(conversationId: conversationId).catchError((_) {}));
      }
    } catch (error) {
      // A failed background reload keeps the last good thread on screen.
      if (!silent || conversation == null) {
        errorMessage = error.toString().replaceFirst('Exception: ', '');
      }
    } finally {
      isLoading = false;
      if (!_disposed) notifyListeners();
    }
  }

  /// Sends a typed message. It shows in the thread at once, marked as
  /// sending, and is swapped for the server's copy when that arrives; if the
  /// send fails it is taken out again. Returns an error string to show, or
  /// null. One at a time, so messages reach the server in the order typed.
  Future<String?> send(String text) async {
    final id = userId;
    final content = text.trim();
    if (id == null) return tr('Log in to send messages.');
    if (content.isEmpty) return null;
    final user = AuthService.currentUser;
    final pending = MessageRecord(
      id: '$pendingMessageIdPrefix${_pendingCount++}',
      conversationId: conversationId,
      senderId: id,
      senderName: '${user?['first_name'] ?? ''} ${user?['last_name'] ?? ''}'.trim(),
      content: content,
      type: MessageType.text,
      sentAt: DateTime.now().toUtc(),
    );
    messages = [...messages, pending];
    isSending = true;
    notifyListeners();
    try {
      final sent = await _messages.sendMessage(
        conversationId: conversationId,
        content: content,
      );
      _dropPending(pending);
      // Sent over REST; the socket echo of the same id is ignored by _merge.
      _merge([sent]);
      return null;
    } catch (error) {
      _dropPending(pending);
      return error.toString().replaceFirst('Exception: ', '');
    } finally {
      isSending = false;
      notifyListeners();
    }
  }

  /// True while a photo is uploading.
  bool isSendingPhoto = false;

  /// How much of the photo or video being sent has gone up, 0 to 1; null
  /// when nothing is uploading.
  double? uploadProgress;

  /// The upload in progress is a video (so the bar can say so).
  bool uploadingVideo = false;

  /// Uploads and sends a photo. Returns an error string to show, or null.
  Future<String?> sendPhoto(File file) async {
    if (userId == null) return tr('Log in to send messages.');
    isSendingPhoto = true;
    uploadProgress = 0;
    uploadingVideo = isVideoSource(file.path);
    notifyListeners();
    try {
      final sent = await _messages.sendPhoto(
        conversationId: conversationId,
        file: file,
        onProgress: (fraction) {
          // A redraw per whole percent, not per chunk.
          if (_disposed || ((fraction * 100).floor() == ((uploadProgress ?? 0) * 100).floor())) return;
          uploadProgress = fraction;
          notifyListeners();
        },
      );
      _merge([sent]);
      return null;
    } catch (error) {
      return error.toString().replaceFirst('Exception: ', '');
    } finally {
      isSendingPhoto = false;
      uploadProgress = null;
      if (!_disposed) notifyListeners();
    }
  }

  /// Accept, decline, counter or cancel the current offer. A counter can
  /// change the handover ([fulfillment]); a seller's decline says why
  /// ([reason]). An accept or withdrawal names the offer the user confirmed
  /// ([offerId]). New offers go through the offer form instead.
  Future<String?> respond(
    NegotiationAction action, {
    double? price,
    double? quantity,
    OfferFulfillment? fulfillment,
    DeclineReason? reason,
    int? offerId,
  }) {
    return _offerAction(() async {
      final negotiationId = conversation!.negotiationId!;
      await _negotiations.respond(
        negotiationId: negotiationId,
        action: action,
        price: price,
        quantity: quantity,
        fulfillment: fulfillment,
        reason: reason,
        offerId: offerId,
      );
    });
  }

  /// Records that the "deal closed" screen (shown once the buyer confirms
  /// receipt) was shown for [negotiationId].
  /// A failure is ignored: at worst the screen shows once more later.
  Future<void> markCelebrated(int negotiationId) async {
    try {
      await _negotiations.markCelebrated(negotiationId: negotiationId);
    } catch (error) {
      debugPrint('Could not record the deal celebration: $error');
    }
  }

  // Every offer step writes a message server-side, so after the call the
  // thread is simply re-fetched rather than patched locally.
  Future<String?> _offerAction(Future<void> Function() call) async {
    if (userId == null || conversation == null) return tr('Log in to make offers.');
    isOfferBusy = true;
    notifyListeners();
    try {
      await call();
      // Accepting takes the quantity off the listing and cancelling puts it
      // back, so every feed showing the listing reloads.
      AppShellController.instance.notifyListingsChanged();
      await refresh(silent: true);
      return null;
    } catch (error) {
      // Usually refused because the other side moved first (the offer was
      // withdrawn or countered meanwhile): show what is on the table now.
      await refresh(silent: true);
      return error.toString().replaceFirst('Exception: ', '');
    } finally {
      isOfferBusy = false;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _pushes?.cancel();
    _connects?.cancel();
    _messages.dispose();
    _negotiations.dispose();
    super.dispose();
  }
}
