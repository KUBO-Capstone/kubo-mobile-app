import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/constants/app_colors.dart';
import '../../../l10n/l10n.dart';
import '../../../shared/data/listing_service.dart';
import '../../../shared/data/message_service.dart';
import '../../../shared/data/negotiation_service.dart';
import '../../../shared/data/order_service.dart';
import '../../../shared/data/review_service.dart';
import '../../../shared/data/synthetic_records.dart';
import '../../../shared/widgets/kubo_avatar.dart';
import '../../../shared/widgets/kubo_back_button.dart';
import '../../../shared/widgets/kubo_more_menu.dart';
import '../../../shared/widgets/kubo_page_route.dart';
import '../../../shared/widgets/kubo_star_rating.dart';
import '../../../shared/widgets/photo_picker_strip.dart';
import '../../deals/screens/deal_celebration_page.dart';
import '../../earnings/screens/lifetime_earnings_page.dart';
import '../../listing/screens/listing_page.dart';
import '../../reviews/screens/write_review_page.dart';
import '../../listing/widgets/make_offer_dialog.dart';
import '../../orders/screens/order_page.dart';
import '../../orders/screens/place_order_page.dart';
import '../../profile/screens/profile_page.dart';
import '../providers/chat_controller.dart';
import '../widgets/chat_input_bar.dart';
import '../widgets/chat_message_bubble.dart';
import '../widgets/chat_product_header.dart';
import '../widgets/delete_conversation_dialog.dart';

/// One buyer/seller thread about a listing. The listing card at the top
/// carries the offer controls; offers, counters and accept/decline show up
/// in the thread as messages, Carousell-style.
class ChatPage extends StatefulWidget {
  const ChatPage({super.key, required this.conversationId});

  static const routeName = '/chat';

  final int conversationId;

  static final Set<_ChatPageState> _open = <_ChatPageState>{};

  /// Whether the thread [conversationId] is the screen on top right now. A
  /// notification about it then neither drops a banner nor opens it again.
  static bool isShowing(int conversationId) => _open.any(
    (state) =>
        state.mounted &&
        state.widget.conversationId == conversationId &&
        (ModalRoute.of(state.context)?.isCurrent ?? false),
  );

  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> with WidgetsBindingObserver {
  late final ChatController _controller;
  final _composer = TextEditingController();
  final _composerFocus = FocusNode();
  final _scroll = ScrollController();
  final _picker = ImagePicker();
  int _renderedCount = 0;

  // Messages tapped to show when they were sent; a second tap hides it.
  // Kept here rather than in each bubble, so it survives the row scrolling
  // out of view and back.
  final Set<String> _timeShown = <String>{};

  void _toggleTime(String messageId) {
    setState(() {
      if (!_timeShown.remove(messageId)) _timeShown.add(messageId);
    });
  }

  // Negotiations already celebrated on this screen, so a refresh that lands
  // before the server records it does not open the page twice.
  final Set<int> _celebrated = <int>{};

  @override
  void initState() {
    super.initState();
    ChatPage._open.add(this);
    WidgetsBinding.instance.addObserver(this);
    _controller = ChatController(conversationId: widget.conversationId);
    _controller.addListener(_scrollToEndOnNewMessages);
    _controller.addListener(_celebrateClosedDeal);
    _controller.start();
  }

  @override
  void dispose() {
    ChatPage._open.remove(this);
    WidgetsBinding.instance.removeObserver(this);
    _controller.removeListener(_scrollToEndOnNewMessages);
    _controller.removeListener(_celebrateClosedDeal);
    _controller.dispose();
    _composer.dispose();
    _composerFocus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  // The keyboard opening shrinks the thread from below; while typing, keep
  // the newest message just above the composer instead of under the keyboard.
  @override
  void didChangeMetrics() {
    if (!_composerFocus.hasFocus) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      _scroll.jumpTo(_scroll.position.maxScrollExtent);
    });
  }

  // Keeps the newest message in view whenever the list grows.
  void _scrollToEndOnNewMessages() {
    final count = _controller.messages.length;
    if (count == _renderedCount) return;
    _renderedCount = count;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      _scroll.animateTo(
        _scroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
      );
    });
  }

  void _showError(String? error) {
    if (error == null || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error)));
  }

  /// "Delete chat" from the menu: asks, deletes it for this user only (a
  /// soft delete), and leaves the chat. The inbox reloads on the way back.
  Future<void> _deleteChat() async {
    final confirmed = await confirmDeleteConversation(context, counterpartyName: _controller.counterpartyName);
    if (!confirmed || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    // This chat's own route: while the delete is on its way the user may
    // have opened something over it (an order, the listing), which must
    // not be the page that closes.
    final route = ModalRoute.of(context);
    try {
      await _controller.deleteForMe();
    } catch (error) {
      _showError(tr('Could not delete the chat. {reason}', {'reason': error.toString().replaceFirst('Exception: ', '')}));
      return;
    }
    messenger.showSnackBar(SnackBar(content: Text(tr('Chat deleted'))));
    if (!navigator.mounted || route == null || !route.isActive) return;
    if (route.isCurrent) {
      navigator.pop();
    } else {
      navigator.removeRoute(route);
    }
  }

  // Opens the "deal closed" screen the first time this person sees a deal
  // the buyer has confirmed receiving: when the buyer's "Order received"
  // arrives over the socket, or on opening the thread later. (A buyer who
  // confirms from the order page sees it there instead.) Accepting an offer
  // only starts the order, so it does not celebrate anything yet.
  void _celebrateClosedDeal() {
    final thread = _controller.conversation;
    final userId = _controller.userId;
    final negotiationId = thread?.negotiationId;
    final orderId = thread?.orderId;
    if (thread == null || userId == null || negotiationId == null || orderId == null || !thread.celebrationPending) return;
    if (_celebrated.contains(negotiationId)) return;
    // Wait until the chat is on top again rather than covering another page.
    if (!(ModalRoute.of(context)?.isCurrent ?? true)) return;
    _celebrated.add(negotiationId);
    _controller.markCelebrated(negotiationId);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final action = await Navigator.of(context).push<DealCelebrationAction>(
        MaterialPageRoute<DealCelebrationAction>(
          fullscreenDialog: true,
          builder: (_) => DealCelebrationPage(
            isSeller: thread.isSeller(userId),
            counterpartyName: thread.counterpartyName(userId),
            cropName: thread.cropName,
            quantity: thread.offeredQuantity ?? 0,
            unit: thread.unit,
            price: thread.offeredPrice ?? 0,
            canReview: thread.canReviewOrder(userId),
          ),
        ),
      );
      if (!mounted) return;
      switch (action) {
        case DealCelebrationAction.writeReview:
          await _rateOrder(orderId);
        case DealCelebrationAction.viewEarnings:
          await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const LifetimeEarningsPage()));
        case null:
          break;
      }
    });
  }

  // Either side rates the other once the order is delivered.
  Future<void> _rateOrder(int orderId) async {
    final service = OrderService();
    try {
      final order = await service.fetchOrder(orderId: orderId);
      if (!mounted) return;
      final review = await Navigator.of(context).push<ReviewRecord>(
        MaterialPageRoute<ReviewRecord>(builder: (_) => WriteReviewPage(order: order)),
      );
      if (review != null && mounted) await _controller.refresh(silent: true);
    } catch (error) {
      _showError(error.toString().replaceFirst('Exception: ', ''));
    } finally {
      service.dispose();
    }
  }

  Future<void> _send() async {
    final text = _composer.text;
    if (text.trim().isEmpty) return;
    _composer.clear();
    final error = await _controller.send(text);
    if (error != null) {
      // Put the text back so a failed send is not lost.
      _composer.text = text;
      _showError(error);
    }
  }

  static const _maxPhotosAtOnce = 5;

  // Camera or gallery; each picked photo goes out as its own message, in
  // the order picked. Stops at the first one that fails.
  Future<void> _sendPhotos() async {
    if (_controller.isSendingPhoto) return;
    final files = await pickPhotos(
      context,
      _picker,
      remaining: _maxPhotosAtOnce,
      max: _maxPhotosAtOnce,
      allowVideo: true,
    );
    if (files == null || files.isEmpty || !mounted) return;
    for (final file in files) {
      final error = await _controller.sendPhoto(file);
      if (error != null) {
        _showError(error);
        return;
      }
    }
  }

  // The offer dialog wants a listing record; build one from the thread.
  SyntheticListingRecord _listingFor(ConversationRecord thread) {
    return SyntheticListingRecord(
      id: '${thread.productId}',
      title: thread.cropName,
      price: 'PHP ${thread.basePrice}',
      locationLabel: thread.sellerLocation,
      regionLabel: '',
      sellerLabel: thread.sellerName,
      imageAssetPath: thread.productImage ?? 'assets/images/Placeholder_img.png',
      productId: thread.productId,
      sellerId: thread.sellerId,
      basePrice: thread.basePrice,
      unit: thread.unit,
      status: thread.productStatus,
      // The offer form only shows the deal methods the listing has.
      allowsMeetup: thread.allowsMeetup,
      allowsDelivery: thread.allowsDelivery,
      farmPickupAvailable: thread.farmPickupAvailable,
    );
  }

  Future<void> _makeOffer(ConversationRecord thread) async {
    final offer = await showMakeOfferDialog(context, _listingFor(thread));
    if (offer == null) return;
    // The dialog already posted the offer; the thread just needs re-reading.
    await _controller.refresh(silent: true);
  }

  Future<void> _respond(
    NegotiationAction action, {
    double? price,
    double? quantity,
    OfferFulfillment? fulfillment,
    DeclineReason? reason,
    int? offerId,
  }) async {
    final error = await _controller.respond(
      action,
      price: price,
      quantity: quantity,
      fulfillment: fulfillment,
      reason: reason,
      offerId: offerId,
    );
    if (error != null) {
      _showError(error);
      return;
    }
    // Accepting an offer with its handover agreed starts the order at once.
    if (action == NegotiationAction.accept && mounted && _controller.conversation?.orderId != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(tr('Offer accepted. Order #{orderId} is in progress.', {'orderId': _controller.conversation!.orderId}))),
      );
    }
  }

  // Buyer turns an accepted offer from before the handover was part of the
  // terms into an order; the server writes the "Placed order" line, so the
  // thread only needs re-reading afterwards.
  Future<void> _placeOrder(ConversationRecord thread) async {
    final offer = thread.negotiation;
    if (offer == null) return;
    final order = await Navigator.of(context).push<OrderRecord>(
      MaterialPageRoute<OrderRecord>(builder: (_) => PlaceOrderPage(offer: offer)),
    );
    if (order == null || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(tr('Order #{id} placed.', {'id': order.id}))),
    );
    await _controller.refresh(silent: true);
  }

  Future<void> _openOrder(int orderId) async {
    await Navigator.of(context).push<bool>(
      KuboPageRoute<bool>(builder: (_) => OrderPage(orderId: orderId, openChat: false)),
    );
    if (mounted) await _controller.refresh(silent: true);
  }

  Future<void> _openListing(ConversationRecord thread) async {
    final service = ListingService();
    try {
      final listing = await service.fetchListing(thread.productId);
      if (!mounted) return;
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ListingPage(listing: listing)));
    } catch (error) {
      _showError(error.toString().replaceFirst('Exception: ', ''));
    } finally {
      service.dispose();
    }
  }

  void _openCounterpartyProfile(ConversationRecord thread, int userId) {
    final otherId = thread.isBuyer(userId) ? thread.sellerId : thread.buyerId;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ProfilePage.forSeller(
          sellerId: otherId,
          sellerName: thread.counterpartyName(userId),
          locationLabel: thread.isBuyer(userId) ? thread.sellerLocation : null,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final thread = _controller.conversation;
        final userId = _controller.userId;

        return Scaffold(
          backgroundColor: AppColors.white,
          appBar: AppBar(
            backgroundColor: AppColors.white,
            surfaceTintColor: Colors.transparent,
            elevation: 0,
            leading: const KuboBackButton(),
            title: Text(
              _controller.counterpartyName,
              style: const TextStyle(color: AppColors.black, fontSize: 16, fontWeight: FontWeight.w700),
            ),
            centerTitle: true,
            actions: [
              if (thread != null)
                KuboMoreMenu(
                  elevation: 0,
                  tooltip: tr('Chat options'),
                  actions: [
                    KuboMenuAction(
                      icon: Icons.delete_outline_rounded,
                      label: tr('Delete chat'),
                      isWarning: true,
                      onSelected: _deleteChat,
                    ),
                  ],
                ),
            ],
          ),
          body: Column(
            children: [
              if (thread != null && userId != null) ...[
                ChatProductHeader(
                  conversation: thread,
                  userId: userId,
                  busy: _controller.isOfferBusy,
                  onMakeOffer: () => _makeOffer(thread),
                  onRespond: _respond,
                  onPlaceOrder: () => _placeOrder(thread),
                  onOpenOrder: _openOrder,
                  onRateOrder: _rateOrder,
                  onOpenListing: () => _openListing(thread),
                ),
              ],
              Expanded(child: _buildThread(userId)),
              // In the body, not the bottom bar: the Scaffold lifts its body
              // above the keyboard but leaves a bottom bar underneath it.
              ChatInputBar(
                controller: _composer,
                focusNode: _composerFocus,
                onSend: _send,
                sending: _controller.isSending,
                onAttachPhoto: thread == null ? null : _sendPhotos,
                sendingPhoto: _controller.isSendingPhoto,
                uploadProgress: _controller.uploadProgress,
                uploadingVideo: _controller.uploadingVideo,
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildThread(int? userId) {
    if (_controller.isLoading && _controller.conversation == null) {
      return const Center(child: CircularProgressIndicator(color: AppColors.green));
    }
    final error = _controller.errorMessage;
    if (error != null && _controller.conversation == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(error, textAlign: TextAlign.center, style: const TextStyle(color: AppColors.gray)),
              const SizedBox(height: 12),
              TextButton(onPressed: _controller.refresh, child: Text(tr('Retry'))),
            ],
          ),
        ),
      );
    }
    final messages = _controller.messages;
    final thread = _controller.conversation;
    // The other person's card opens the thread and scrolls away with it,
    // so a long chat gets the whole screen.
    final Widget counterparty = thread == null || userId == null
        ? const SizedBox.shrink()
        : _CounterpartyBlock(
            name: thread.counterpartyName(userId),
            photo: thread.counterpartyPhoto(userId),
            location: thread.isBuyer(userId) ? thread.sellerLocation : null,
            rating: thread.counterpartyRating(userId),
            reviewCount: thread.counterpartyReviewCount(userId),
            onTap: () => _openCounterpartyProfile(thread, userId),
          );
    if (messages.isEmpty) {
      return ListView(
        controller: _scroll,
        children: [
          counterparty,
          Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              tr('No messages yet. Say hello or make an offer.'),
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.gray, fontSize: 13),
            ),
          ),
        ],
      );
    }
    final live = _liveOfferMessageId(messages);
    return ListView.builder(
      controller: _scroll,
      padding: const EdgeInsets.only(bottom: 8),
      itemCount: messages.length + 1,
      itemBuilder: (_, index) {
        if (index == 0) return counterparty;
        final message = messages[index - 1];
        final isOfferCard = _isOfferCard(message);
        return ChatMessageBubble(
          message: message,
          isMine: userId != null && message.isMine(userId),
          onOpenOrder: _openOrder,
          superseded: isOfferCard && message.id != live,
          // Withdrawn, Replaced, Accepted or Declined, as the server recorded
          // it; cards from before it kept a history fall back to the above.
          outcome: isOfferCard ? thread?.statusOfOffer(message.offerId) : null,
          senderPhoto: thread?.photoOf(message.senderId),
          showTime: _timeShown.contains(message.id),
          onToggleTime: () => _toggleTime(message.id),
        );
      },
    );
  }

  static bool _isOfferCard(MessageRecord message) =>
      message.type == MessageType.offer || message.type == MessageType.counter;

  // The one offer card still on the table: the newest offer or counter of
  // the open offer that the history does not say was closed. A withdrawn
  // counter is skipped, so the offer it had replaced is live again.
  String? _liveOfferMessageId(List<MessageRecord> messages) {
    final thread = _controller.conversation;
    if (thread == null || !thread.hasOpenOffer) return null;
    for (final message in messages.reversed) {
      if (!_isOfferCard(message) || message.negotiationId != thread.negotiationId) continue;
      final status = thread.statusOfOffer(message.offerId);
      if (status == null || status == OfferStepStatus.active) return message.id;
    }
    return null;
  }
}

/// The avatar / name / location / rating block under the listing card.
class _CounterpartyBlock extends StatelessWidget {
  const _CounterpartyBlock({
    required this.name,
    required this.onTap,
    required this.rating,
    required this.reviewCount,
    this.location,
    this.photo,
  });

  final String name;
  final String? photo;
  final String? location;
  final double? rating;
  final int reviewCount;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
        child: Column(
          children: [
            KuboAvatar(photoUrl: photo, size: 44),
            const SizedBox(height: 6),
            Text(
              name,
              style: const TextStyle(color: AppColors.black, fontSize: 14, fontWeight: FontWeight.w800),
            ),
            if (location != null) ...[
              const SizedBox(height: 2),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.location_on_outlined, size: 12, color: AppColors.gray),
                  const SizedBox(width: 2),
                  Text(location!, style: const TextStyle(color: AppColors.gray, fontSize: 12)),
                ],
              ),
            ],
            const SizedBox(height: 4),
            KuboRatingLine(average: rating, count: reviewCount, fontSize: 11),
          ],
        ),
      ),
    );
  }
}
