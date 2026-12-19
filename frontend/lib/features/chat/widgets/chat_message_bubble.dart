import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/utils/formatters.dart' show messageSentLabel;
import '../../../l10n/l10n.dart';
import '../../../shared/data/message_service.dart';
import '../../../shared/data/negotiation_service.dart';
import '../../../shared/widgets/kubo_avatar.dart';
import '../../../shared/widgets/kubo_image.dart';
import '../../../shared/widgets/kubo_photo_viewer.dart';
import '../../../shared/widgets/kubo_video.dart';
import 'counter_offer_dialog.dart';

/// One line of the thread. Text lines are grey bubbles with the sender's
/// avatar on the outside, as in the wireframe; offer events are the same
/// shape with a green border and a bold headline so the negotiation stands
/// out from the small talk around it. Order events look like offer events
/// and open the order when tapped.
class ChatMessageBubble extends StatelessWidget {
  const ChatMessageBubble({
    super.key,
    required this.message,
    required this.isMine,
    this.onOpenOrder,
    this.superseded = false,
    this.outcome,
    this.senderPhoto,
    this.showTime = false,
    this.onToggleTime,
  });

  final MessageRecord message;
  final bool isMine;

  /// Shows when the message was sent, under the bubble. The thread keeps
  /// which ones are open, so it survives the row scrolling away and back.
  final bool showTime;

  /// Called when the bubble is tapped to show or hide its time. Only text
  /// and offer lines take it: a photo, video or order line has its own tap.
  final VoidCallback? onToggleTime;

  /// Whether a tap on this line shows its time: a line with no tap of its
  /// own that the server has stored.
  bool get _tapShowsTime =>
      onToggleTime != null &&
      !message.isPending &&
      message.sentAt != null &&
      (message.type == MessageType.text || message.type.isOfferEvent) &&
      message.imageUrl == null;

  /// The sender's profile photo for the avatar; null shows the person icon.
  final String? senderPhoto;

  /// An offer or counter whose terms a later counter replaced, or that was
  /// closed since. Drawn faded and labelled, so the only live offer is the
  /// one on the card at the top. [outcome], when known, says which.
  final bool superseded;

  /// What became of an offer or counter card: anything but
  /// [OfferStepStatus.active] draws it faded with a label saying so
  /// (Withdrawn, Replaced, Accepted, Declined), so the history stays readable.
  final OfferStepStatus? outcome;

  /// Called with the order id when an order event is tapped.
  final void Function(int orderId)? onOpenOrder;

  @override
  Widget build(BuildContext context) {
    final orderId = message.orderId;
    final Widget bubble = message.type == MessageType.order
        ? _OrderBubble(
            message: message,
            onTap: orderId == null || onOpenOrder == null ? null : () => onOpenOrder!(orderId),
          )
        : message.type == MessageType.video && message.imageUrl != null
            ? KuboVideoTile(source: message.imageUrl!, width: 200, height: 240)
            : message.type == MessageType.photo && message.imageUrl != null
                ? _PhotoBubble(message: message)
                : message.type.isOfferEvent
                    ? _OfferBubble(
                        message: message,
                        closedLabel: switch (outcome) {
                          OfferStepStatus.withdrawn => tr('Withdrawn'),
                          OfferStepStatus.superseded => tr('Replaced'),
                          OfferStepStatus.accepted => tr('Accepted'),
                          OfferStepStatus.declined => tr('Declined'),
                          OfferStepStatus.active => null,
                          null => superseded ? tr('Replaced') : null,
                        },
                      )
                    : _TextBubble(message: message);
    final avatar = Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: KuboAvatar(photoUrl: senderPhoto, size: 24),
    );

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Column(
        crossAxisAlignment: isMine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: [
          Padding(
            padding: EdgeInsets.only(left: isMine ? 0 : 32, right: isMine ? 32 : 0, bottom: 3),
            child: Text(
              message.senderName,
              style: const TextStyle(color: AppColors.gray, fontSize: 10),
            ),
          ),
          Row(
            mainAxisAlignment: isMine ? MainAxisAlignment.end : MainAxisAlignment.start,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              if (!isMine) ...[avatar, const SizedBox(width: 8)],
              Flexible(child: _tappable(_faded(bubble))),
              if (isMine) ...[const SizedBox(width: 8), avatar],
            ],
          ),
          if (message.isPending)
            Padding(
              padding: EdgeInsets.only(right: 32, top: 3),
              child: Text(tr('Sending…'), style: TextStyle(color: AppColors.gray, fontSize: 10)),
            ),
          // Opens and closes smoothly instead of pushing the thread in a jump.
          AnimatedSize(
            duration: const Duration(milliseconds: 150),
            curve: Curves.easeOut,
            alignment: isMine ? Alignment.topRight : Alignment.topLeft,
            child: showTime && _tapShowsTime
                ? Padding(
                    padding: EdgeInsets.only(left: isMine ? 0 : 32, right: isMine ? 32 : 0, top: 3),
                    child: MessageSentTime(
                      message.sentAt,
                      key: ValueKey('message-time-${message.id}'),
                    ),
                  )
                : const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }

  // Faded until the server has it (ChatController.send).
  Widget _faded(Widget bubble) => message.isPending ? Opacity(opacity: 0.6, child: bubble) : bubble;

  // A tap on a text or offer line shows or hides when it was sent. Buttons
  // inside an offer card still take their own taps first.
  Widget _tappable(Widget bubble) {
    if (!_tapShowsTime) return bubble;
    return Semantics(
      hint: showTime ? tr('Hide the time sent') : tr('Show the time sent'),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onToggleTime,
        child: bubble,
      ),
    );
  }
}

/// When a message was sent ("Today 3:05 PM"). Today becomes Yesterday while
/// the chat is open, so it is worked out again at midnight and when the app
/// comes back to the front.
class MessageSentTime extends StatefulWidget {
  const MessageSentTime(this.sentAt, {super.key, this.now = DateTime.now});

  final DateTime? sentAt;

  /// The clock; tests pass their own.
  final DateTime Function() now;

  @override
  State<MessageSentTime> createState() => _MessageSentTimeState();
}

class _MessageSentTimeState extends State<MessageSentTime> {
  late final AppLifecycleListener _lifecycle;
  Timer? _midnight;

  @override
  void initState() {
    super.initState();
    // Timers stop while the phone sleeps, so midnight can pass unnoticed.
    _lifecycle = AppLifecycleListener(onResume: _update);
    _waitForMidnight();
  }

  void _waitForMidnight() {
    _midnight?.cancel();
    final now = widget.now();
    _midnight = Timer(DateTime(now.year, now.month, now.day + 1).difference(now), _update);
  }

  void _update() {
    setState(() {});
    _waitForMidnight();
  }

  @override
  void dispose() {
    _midnight?.cancel();
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Text(
      messageSentLabel(widget.sentAt, now: widget.now()),
      style: const TextStyle(color: AppColors.gray, fontSize: 10),
    );
  }
}

class _TextBubble extends StatelessWidget {
  const _TextBubble({required this.message});

  final MessageRecord message;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(maxWidth: 280),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: AppColors.softBackground,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        message.content,
        style: const TextStyle(color: AppColors.black, fontSize: 13, height: 1.35),
      ),
    );
  }
}

/// A photo sent in the chat; a tap opens it full screen.
class _PhotoBubble extends StatelessWidget {
  const _PhotoBubble({required this.message});

  final MessageRecord message;

  static const double _width = 200;
  static const double _height = 240;

  @override
  Widget build(BuildContext context) {
    final url = message.imageUrl!;
    final tag = KuboPhotoHeroTag(message.id, 0);
    return Semantics(
      button: true,
      label: tr('Photo from {senderName}', {'senderName': message.senderName}),
      onTapHint: tr('view full screen'),
      excludeSemantics: true,
      child: Material(
        color: AppColors.softBackground,
        borderRadius: BorderRadius.circular(10),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => KuboPhotoViewer.open(
            context,
            photos: [url],
            heroTagFor: (_) => tag,
            placeholderFor: (_) => kuboImageProvider(url),
          ),
          child: Hero(
            tag: tag,
            child: KuboImage(url, width: _width, height: _height),
          ),
        ),
      ),
    );
  }
}

class _OfferBubble extends StatelessWidget {
  const _OfferBubble({required this.message, this.closedLabel});

  final MessageRecord message;

  /// Set on an offer or counter that is no longer on the table: what became
  /// of it. The card is then faded and its terms struck through.
  final String? closedLabel;

  @override
  Widget build(BuildContext context) {
    final superseded = closedLabel != null;
    final price = message.offerPrice;
    final quantity = message.offerQuantity;
    final details = message.offerDetails;
    final reason = message.declineReason;
    // A withdrawal is news, not a live offer: grey, like the card it closed.
    final accent = superseded || message.type == MessageType.withdrawn ? AppColors.gray : AppColors.green;
    final headline = switch (message.type) {
      MessageType.offer => tr('Offer'),
      MessageType.counter => tr('Counter Offer'),
      MessageType.accepted => tr('Offer Accepted'),
      MessageType.declined => tr('Offer Declined'),
      MessageType.cancelled => tr('Deal Cancelled'),
      MessageType.withdrawn => tr('Offer Withdrawn'),
      MessageType.text || MessageType.order || MessageType.photo || MessageType.video => '',
    };
    final terms = price == null
        ? trEvent(message.content)
        : 'PHP ${formatAmount(price)}${quantity == null ? '' : ' × ${formatAmount(quantity)}'}';
    final total = price != null && quantity != null ? price * quantity : null;

    return Opacity(
      opacity: superseded ? 0.6 : 1,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 280),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(
          color: superseded ? AppColors.softBackground : AppColors.white,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: accent, width: 1.2),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  headline,
                  style: TextStyle(color: accent, fontSize: 11, fontWeight: FontWeight.w700),
                ),
                if (superseded) ...[
                  const SizedBox(width: 6),
                  Text(
                    closedLabel!,
                    style: const TextStyle(color: AppColors.gray, fontSize: 10, fontWeight: FontWeight.w700),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 2),
            Text(
              terms,
              style: TextStyle(
                color: AppColors.black,
                fontSize: 14,
                fontWeight: FontWeight.w800,
                decoration: superseded ? TextDecoration.lineThrough : null,
              ),
            ),
            if (total != null)
              Text(
                tr('Total PHP {total}', {'total': formatAmount(total)}),
                style: const TextStyle(color: AppColors.gray, fontSize: 12),
              ),
            if ((details ?? '').isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 3),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.place_outlined, size: 12, color: accent),
                    const SizedBox(width: 3),
                    Flexible(
                      child: Text(trServer(details!), style: const TextStyle(color: AppColors.black, fontSize: 12, fontWeight: FontWeight.w600)),
                    ),
                  ],
                ),
              ),
            if (message.type == MessageType.declined && reason != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  tr('Reason: {label}', {'label': tr(reason.label)}),
                  style: const TextStyle(color: Colors.redAccent, fontSize: 12, fontWeight: FontWeight.w700),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _OrderBubble extends StatelessWidget {
  const _OrderBubble({required this.message, required this.onTap});

  final MessageRecord message;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    // Ink, not a Container, so the tap ripple shows over the white fill.
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 280),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Ink(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(
          color: AppColors.white,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: AppColors.green, width: 1.2),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.local_shipping_outlined, size: 13, color: AppColors.green),
                SizedBox(width: 4),
                Text(
                  tr('Order Update'),
                  style: TextStyle(color: AppColors.green, fontSize: 11, fontWeight: FontWeight.w700),
                ),
              ],
            ),
            const SizedBox(height: 2),
            Text(
              trEvent(message.content),
              style: const TextStyle(color: AppColors.black, fontSize: 13, fontWeight: FontWeight.w600, height: 1.35),
            ),
            if (onTap != null)
              Padding(
                padding: EdgeInsets.only(top: 4),
                child: Text(tr('View Order'), style: TextStyle(color: AppColors.gray, fontSize: 12)),
              ),
          ],
        ),
      ),
        ),
      ),
    );
  }
}
