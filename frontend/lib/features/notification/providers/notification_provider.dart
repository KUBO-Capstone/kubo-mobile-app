import 'package:http/http.dart' as http;

import '../../../core/constants/api_config.dart';
import '../../../l10n/l10n.dart';
import '../../../shared/data/api_request.dart';

/// What the notifications page can narrow the list to.
enum NotificationFilter {
  all('All'),
  unread('Unread'),
  messages('Messages'),
  offers('Offers'),
  orders('Orders'),
  reviews('Reviews');

  const NotificationFilter(this.label);

  final String label;

  bool matches(NotificationRecord notification) => switch (this) {
        NotificationFilter.all => true,
        NotificationFilter.unread => !notification.isRead,
        _ => notification.category == this,
      };
}

/// What a notification is about, so tapping it opens that screen. Mirrors
/// backend/src/services/notification-target.ts.
enum NotificationTargetType {
  /// A chat message: opens the thread.
  message,

  /// An offer, counter, accept, decline or withdrawal: opens the thread,
  /// whose card at the top carries the offer.
  offer,

  /// An order update: opens the order.
  order,

  /// A review of an order: opens the order, where the reviews show.
  review,
}

class NotificationTarget {
  const NotificationTarget({required this.type, this.conversationId, this.negotiationId, this.orderId});

  /// Null when [json] names nothing the app can open (an older
  /// notification, or a type this version does not know).
  static NotificationTarget? fromJson(Object? json) {
    if (json is! Map) return null;
    final type = NotificationTargetType.values.where((value) => value.name == json['type']).firstOrNull;
    if (type == null) return null;
    final target = NotificationTarget(
      type: type,
      conversationId: (json['conversation_id'] as num?)?.toInt(),
      negotiationId: (json['negotiation_id'] as num?)?.toInt(),
      orderId: (json['order_id'] as num?)?.toInt(),
    );
    return target.isOpenable ? target : null;
  }

  /// From a push notification, whose data can only carry text.
  static NotificationTarget? fromPush(Map<String, dynamic> data) => fromJson({
    'type': data['type'],
    for (final key in ['conversation_id', 'negotiation_id', 'order_id']) key: int.tryParse('${data[key]}'),
  });

  final NotificationTargetType type;
  final int? conversationId;
  final int? negotiationId;
  final int? orderId;

  bool get opensOrder => type == NotificationTargetType.order || type == NotificationTargetType.review;

  bool get isOpenable => opensOrder ? orderId != null : conversationId != null;

  @override
  bool operator ==(Object other) =>
      other is NotificationTarget &&
      other.type == type &&
      other.conversationId == conversationId &&
      other.negotiationId == negotiationId &&
      other.orderId == orderId;

  @override
  int get hashCode => Object.hash(type, conversationId, negotiationId, orderId);
}

class NotificationRecord {
  const NotificationRecord({
    this.id,
    this.isRead = true,
    required this.title,
    required this.message,
    required this.createdAt,
    required this.sender,
    required this.recipient,
    this.product,
    this.target,
  });

  factory NotificationRecord.fromJson(Map<String, dynamic> json) {
    final createdAtText = json['created_at']?.toString() ?? '';
    final hasTimeZone = RegExp(r'(?:[zZ]|[+-]\d{2}:?\d{2})$').hasMatch(createdAtText);
    final createdAt = DateTime.tryParse(hasTimeZone ? createdAtText : '${createdAtText}Z');
    return NotificationRecord(
      id: (json['notification_id'] as num?)?.toInt(),
      isRead: json['is_read'] != false,
      title: json['title']?.toString() ?? tr('Notification'),
      message: json['message']?.toString() ?? '',
      createdAt: createdAt?.toLocal(),
      sender: json['sender'] is Map<String, dynamic>
          ? PersonDetails.fromJson(json['sender'] as Map<String, dynamic>)
          : null,
      recipient: PersonDetails.fromJson(
        (json['recipient'] as Map<String, dynamic>?) ?? const <String, dynamic>{},
      ),
      product: json['product'] is Map<String, dynamic>
          ? ProductDetails.fromJson(json['product'] as Map<String, dynamic>)
          : null,
      target: NotificationTarget.fromJson(json['target']),
    );
  }

  final int? id;

  /// The screen tapping it opens; null for notifications from before the
  /// server recorded one, which open their detail page.
  final NotificationTarget? target;

  /// False until the person opens it or taps Mark All as Read.
  final bool isRead;
  final String title;
  final String message;
  final DateTime? createdAt;

  /// Which filter this belongs under, from the title the server gives it
  /// (see notificationTitle in backend/src/services/chat.service.ts).
  NotificationFilter get category => switch (title) {
        'New Offer' || 'Offer Update' => NotificationFilter.offers,
        'Order Update' || 'Delivered' => NotificationFilter.orders,
        'New Review' => NotificationFilter.reviews,
        // Order events from before they had their own title.
        _ when RegExp(r'^(Order #|Placed order|Received order|Picked up order|Shipped order)').hasMatch(message) =>
          NotificationFilter.orders,
        _ => NotificationFilter.messages,
      };

  NotificationRecord asRead() => NotificationRecord(
        id: id,
        isRead: true,
        title: title,
        message: message,
        createdAt: createdAt,
        sender: sender,
        recipient: recipient,
        product: product,
        target: target,
      );
  final PersonDetails? sender;
  final PersonDetails recipient;
  final ProductDetails? product;

  /// [message] in the app's language. What someone typed in a chat is never
  /// translated, even when it reads like one of the app's own lines.
  String get shownMessage => title == 'New Message' && !message.startsWith('Sent a ') ? message : trEvent(message);

  String get displayMessage {
    const maxLength = 96;
    final text = shownMessage;
    if (text.length <= maxLength) return text;
    return '${text.substring(0, maxLength).trimRight()}...';
  }

  String get date {
    final value = createdAt;
    if (value == null) return '';
    return '${value.month.toString().padLeft(2, '0')}/${value.day.toString().padLeft(2, '0')}/${value.year}';
  }

  String get time {
    final value = createdAt;
    if (value == null) return '';
    return '${value.hour.toString().padLeft(2, '0')}:${value.minute.toString().padLeft(2, '0')}';
  }
}

class PersonDetails {
  const PersonDetails({required this.name, required this.email});

  factory PersonDetails.fromJson(Map<String, dynamic> json) {
    return PersonDetails(
      name: json['name']?.toString() ?? tr('Unknown user'),
      email: json['email']?.toString() ?? '',
    );
  }

  final String name;
  final String email;
}

class ProductDetails {
  const ProductDetails({
    required this.name,
    required this.category,
    required this.price,
    required this.quantity,
    required this.unit,
    required this.status,
    this.image,
  });

  factory ProductDetails.fromJson(Map<String, dynamic> json) {
    return ProductDetails(
      name: json['name']?.toString() ?? tr('Product'),
      category: json['category']?.toString() ?? tr('Produce'),
      price: (json['price'] as num?)?.toDouble() ?? 0,
      quantity: (json['quantity'] as num?)?.toDouble() ?? 0,
      unit: json['unit']?.toString() ?? '',
      status: json['status']?.toString() ?? 'unknown',
      image: resolveMediaUrl(json['image']?.toString()),
    );
  }

  final String name;
  final String category;
  final double price;
  final double quantity;
  final String unit;
  final String status;
  final String? image;
}

class NotificationProvider {
  NotificationProvider({http.Client? client}) : _client = client ?? apiClient();

  final http.Client _client;

  Future<List<NotificationRecord>> fetchNotifications() async {
    final response = await sendRequest(
      () => _client.get(Uri.parse('${ApiConfig.baseUrl}/notifications')),
    );
    final data = readData(response) as List<dynamic>;
    return data
        .whereType<Map<String, dynamic>>()
        .map(NotificationRecord.fromJson)
        .toList(growable: false);
  }

  Future<int> fetchUnreadCount() async {
    final response = await sendRequest(
      () => _client.get(Uri.parse('${ApiConfig.baseUrl}/notifications/unread-count')),
    );
    final data = readData(response) as Map<String, dynamic>;
    return (data['unread'] as num?)?.toInt() ?? 0;
  }

  Future<void> markRead(int notificationId) async {
    final response = await sendRequest(
      () => _client.patch(Uri.parse('${ApiConfig.baseUrl}/notifications/$notificationId/read')),
    );
    checkResponse(response);
  }

  Future<void> markAllRead() async {
    final response = await sendRequest(
      () => _client.patch(Uri.parse('${ApiConfig.baseUrl}/notifications/read')),
    );
    checkResponse(response);
  }

  void dispose() => _client.close();
}
