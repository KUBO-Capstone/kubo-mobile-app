import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';

import '../../core/constants/api_config.dart';
import '../../l10n/l10n.dart';
import 'api_request.dart';
import 'review_service.dart';
import 'trip_estimate.dart';

/// Lifecycle of an order. Mirrors the `orders.order_status` CHECK constraint.
///
/// [inTransit] means different things per delivery method: a courier parcel
/// is on its way, meetup produce has been dropped at the bagsakan center and
/// is waiting for the buyer, or farm pickup produce is ready at the farm —
/// see [OrderRecord.statusLabel].
enum OrderStatus {
  pending,
  inTransit,
  delivered,
  cancelled;

  static OrderStatus parse(String? raw) {
    switch (raw) {
      case 'in transit':
        return inTransit;
      case 'delivered':
        return delivered;
      case 'cancelled':
        return cancelled;
      default:
        return pending;
    }
  }

  bool get isOpen => this == pending || this == inTransit;
}

/// How the buyer gets the produce. Mirrors `orders.delivery_method`:
/// pickup at a bagsakan center ([meetup]), a courier, or pickup at the
/// seller's farm ([farm]).
enum DeliveryMethod {
  meetup,
  courier,
  farm;

  static DeliveryMethod parse(String? raw) => switch (raw) {
        'courier' => courier,
        'farm' => farm,
        _ => meetup,
      };
}

/// Actions accepted by `PATCH /api/orders/:id`.
enum OrderAction { ship, deliver, cancel }

/// One order, as returned by `GET /api/orders`. An order is always exactly
/// one accepted negotiation, so the single line item is flattened onto it.
class OrderRecord {
  const OrderRecord({
    required this.id,
    required this.negotiationId,
    required this.conversationId,
    required this.buyerId,
    required this.sellerId,
    required this.buyerName,
    required this.sellerName,
    required this.productId,
    required this.cropName,
    required this.unit,
    required this.quantity,
    required this.price,
    required this.total,
    required this.status,
    required this.deliveryMethod,
    required this.orderDate,
    required this.updatedAt,
    this.productImage,
    this.centerId,
    this.centerName,
    this.centerLocation,
    this.centerAddress,
    this.courierName,
    this.trackingNumber,
    this.handoverPhotos = const <String>[],
    this.pickupAddress,
    this.pickupLandmark,
    this.pickupLatitude,
    this.pickupLongitude,
    this.shippedAt,
    this.myReview,
    this.theirReview,
    this.tripEstimate,
  });

  factory OrderRecord.fromJson(Map<String, dynamic> json) {
    ReviewRecord? review(Object? raw) => raw is Map<String, dynamic> ? ReviewRecord.fromJson(raw) : null;
    return OrderRecord(
      id: (json['order_id'] as num).toInt(),
      negotiationId: (json['negotiation_id'] as num).toInt(),
      conversationId: (json['conversation_id'] as num).toInt(),
      buyerId: (json['buyer_id'] as num).toInt(),
      sellerId: (json['seller_id'] as num).toInt(),
      buyerName: json['buyer_name']?.toString() ?? tr('Buyer'),
      sellerName: json['seller_name']?.toString() ?? tr('Seller'),
      productId: (json['product_id'] as num).toInt(),
      cropName: json['crop_name']?.toString() ?? tr('Listing'),
      unit: json['unit_measurement']?.toString() ?? '',
      productImage: resolveMediaUrl(json['product_image']?.toString()),
      quantity: (json['quantity'] as num).toDouble(),
      price: (json['negotiated_price'] as num).toDouble(),
      total: (json['total_amount'] as num).toDouble(),
      status: OrderStatus.parse(json['order_status']?.toString()),
      deliveryMethod: DeliveryMethod.parse(json['delivery_method']?.toString()),
      centerId: (json['drop_off_center_id'] as num?)?.toInt(),
      centerName: json['center_name']?.toString(),
      centerLocation: json['center_location']?.toString(),
      centerAddress: json['center_address']?.toString(),
      courierName: json['courier_name']?.toString(),
      trackingNumber: json['tracking_number']?.toString(),
      handoverPhotos: (json['handover_photos'] as List<dynamic>? ?? const <dynamic>[])
          .whereType<String>()
          .map(resolveMediaUrl)
          .whereType<String>()
          .toList(growable: false),
      pickupAddress: json['pickup_address']?.toString(),
      pickupLandmark: json['pickup_landmark']?.toString(),
      pickupLatitude: (json['pickup_latitude'] as num?)?.toDouble(),
      pickupLongitude: (json['pickup_longitude'] as num?)?.toDouble(),
      shippedAt: DateTime.tryParse(json['shipped_at']?.toString() ?? ''),
      orderDate: DateTime.tryParse(json['order_date']?.toString() ?? ''),
      updatedAt: DateTime.tryParse(json['updated_at']?.toString() ?? ''),
      myReview: review(json['my_review']),
      theirReview: review(json['their_review']),
      tripEstimate: TripEstimate.fromJson(json['trip_estimate']),
    );
  }

  /// What the signed-in user wrote about the other party; null until then.
  final ReviewRecord? myReview;

  /// About how far the buyer and the seller are from each other. Only on an
  /// order fetched by itself, and null without an address on either side.
  final TripEstimate? tripEstimate;

  /// What the other party wrote about the signed-in user.
  final ReviewRecord? theirReview;

  final int id;
  final int negotiationId;

  /// The buyer/seller thread the order was placed from.
  final int conversationId;
  final int buyerId;
  final int sellerId;
  final String buyerName;
  final String sellerName;
  final int productId;
  final String cropName;
  final String unit;
  final String? productImage;
  final double quantity;

  /// Agreed price per [unit].
  final double price;
  final double total;
  final OrderStatus status;
  final DeliveryMethod deliveryMethod;

  /// Bagsakan center for a meetup order; null for courier.
  final int? centerId;
  final String? centerName;
  final String? centerLocation;
  final String? centerAddress;

  /// Set once the seller hands a courier order over.
  final String? courierName;
  final String? trackingNumber;

  /// Photos the seller took of the produce as they handed it over; empty
  /// when they added none.
  final List<String> handoverPhotos;

  /// Farm pickup only: where the buyer collects the produce, as the farm was
  /// when the order was made. Only the order's buyer and seller get these;
  /// null on other orders and once the seller deleted their account.
  final String? pickupAddress;
  final String? pickupLandmark;
  final double? pickupLatitude;
  final double? pickupLongitude;

  /// When the seller marked it shipped / dropped off; null before that, and
  /// on orders shipped before this was recorded.
  final DateTime? shippedAt;
  final DateTime? orderDate;
  final DateTime? updatedAt;

  bool isBuyer(int userId) => buyerId == userId;
  bool isSeller(int userId) => sellerId == userId;

  String counterpartyName(int userId) => isBuyer(userId) ? sellerName : buyerName;

  /// Pickup at a bagsakan center.
  bool get isMeetup => deliveryMethod == DeliveryMethod.meetup;

  /// Pickup at the seller's farm.
  bool get isFarmPickup => deliveryMethod == DeliveryMethod.farm;

  /// The buyer collects the produce (at a center or the farm); no courier.
  bool get buyerCollects => deliveryMethod != DeliveryMethod.courier;

  /// The farm's pin, for a map link; null when it is not on the order.
  bool get hasPickupPoint => pickupLatitude != null && pickupLongitude != null;

  /// Status in words that fit the delivery method. A pending order is one
  /// whose offer was accepted and that the seller is getting ready.
  String get statusLabel {
    switch (status) {
      case OrderStatus.pending:
        return tr('In Progress');
      case OrderStatus.inTransit:
        return buyerCollects ? tr('Ready for Pickup') : tr('Out for Delivery');
      case OrderStatus.delivered:
        return tr('Received');
      case OrderStatus.cancelled:
        return tr('Cancelled');
    }
  }

  /// "Pickup at Malolos Kubo Bagsakan Center" / "Pickup at the farm" /
  /// "Lalamove delivery".
  String get handoverLabel => switch (deliveryMethod) {
        DeliveryMethod.meetup => tr('Pickup at {center}', {'center': centerName ?? tr('a bagsakan center')}),
        DeliveryMethod.farm => tr('Pickup at the farm'),
        DeliveryMethod.courier => tr('{courier} delivery', {'courier': courierName ?? tr('Courier')}),
      };

  /// The seller's next move: drop it at the center, have it ready at the
  /// farm, or hand it to a courier.
  bool canShip(int userId) => isSeller(userId) && status == OrderStatus.pending;

  /// The buyer's next move: tap "Order received" once the produce is in
  /// hand. That closes the deal and opens the review.
  bool canDeliver(int userId) => isBuyer(userId) && status == OrderStatus.inTransit;

  /// Either side may back out while nothing has moved yet.
  bool canCancel(int userId) =>
      (isBuyer(userId) || isSeller(userId)) && status == OrderStatus.pending;

  /// Once delivered, each side rates the other once.
  bool canReview(int userId) =>
      (isBuyer(userId) || isSeller(userId)) && status == OrderStatus.delivered && myReview == null;
}

/// HTTP client for the order endpoints. The acting user is whoever the token
/// says is signed in.
class OrderService {
  OrderService({http.Client? client}) : _client = client ?? apiClient();

  String get _baseUrl => ApiConfig.baseUrl;
  final http.Client _client;

  Map<String, String> get _json => const {'Content-Type': 'application/json'};

  /// Orders the signed-in user is a party to. `role` narrows to `buyer`
  /// (purchases) or `seller` (sales).
  Future<List<OrderRecord>> fetchOrders({String? role}) async {
    final uri = Uri.parse('$_baseUrl/orders').replace(queryParameters: {
      if (role != null) 'role': role,
    });
    final response = await sendRequest(() => _client.get(uri));
    return (readData(response) as List<dynamic>)
        .whereType<Map<String, dynamic>>()
        .map(OrderRecord.fromJson)
        .toList(growable: false);
  }

  Future<OrderRecord> fetchOrder({required int orderId}) async {
    final uri = Uri.parse('$_baseUrl/orders/$orderId');
    final response = await sendRequest(() => _client.get(uri));
    return OrderRecord.fromJson(readData(response) as Map<String, dynamic>);
  }

  /// Turns an accepted negotiation into an order. `centerId` is required for
  /// [DeliveryMethod.meetup] and ignored for the others.
  Future<OrderRecord> placeOrder({
    required int negotiationId,
    required DeliveryMethod method,
    int? centerId,
  }) async {
    final response = await sendRequest(
      () => _client.post(
        Uri.parse('$_baseUrl/orders'),
        headers: _json,
        body: jsonEncode({
          'negotiation_id': negotiationId,
          'delivery_method': method.name,
          if (centerId != null) 'drop_off_center_id': centerId,
        }),
      ),
    );
    return OrderRecord.fromJson(readData(response) as Map<String, dynamic>);
  }

  /// Ship, deliver, or cancel. Courier details are only read for a ship on
  /// a courier order.
  Future<OrderRecord> respond({
    required int orderId,
    required OrderAction action,
    String? courierName,
    String? trackingNumber,
    List<String>? photos,
  }) async {
    final response = await sendRequest(
      () => _client.patch(
        Uri.parse('$_baseUrl/orders/$orderId'),
        headers: _json,
        body: jsonEncode({
          'action': action.name,
          if (courierName != null) 'courier_name': courierName,
          if (trackingNumber != null) 'tracking_number': trackingNumber,
          if (photos != null) 'photos': photos,
        }),
      ),
    );
    return OrderRecord.fromJson(readData(response) as Map<String, dynamic>);
  }

  /// Stores the seller's photos of the produce being handed over on
  /// [orderId] and returns their server paths, in the same order, for the
  /// ship action's `photos`.
  Future<List<String>> uploadHandoverPhotos({required int orderId, required List<File> files}) async {
    if (files.isEmpty) return const <String>[];
    final request = http.MultipartRequest('POST', Uri.parse('$_baseUrl/orders/$orderId/handover/photos'));
    for (final file in files) {
      final subtype = switch (file.path.split('.').last.toLowerCase()) {
        'png' => 'png',
        'webp' => 'webp',
        _ => 'jpeg',
      };
      request.files.add(await http.MultipartFile.fromPath('photos', file.path, contentType: MediaType('image', subtype)));
    }
    // Photos take longer than the usual JSON round trip on rural data.
    final response = await sendRequest(
      () async => http.Response.fromStream(await _client.send(request)),
      timeout: const Duration(seconds: 90),
    );
    final data = readData(response) as Map<String, dynamic>;
    return (data['images'] as List<dynamic>).whereType<String>().toList(growable: false);
  }

  void dispose() => _client.close();
}
