/// Trust signals for the "Sold By" section of a listing (`seller_stats` on
/// `GET /products/:id`): how long the seller has been on Kubo, how many
/// deals they have seen through, and how quickly they usually answer an
/// offer.
class SellerStats {
  const SellerStats({this.memberSince, this.completedDeals = 0, this.typicalOfferReplyMinutes});

  /// Null for anything that is not a stats object.
  static SellerStats? fromJson(Object? json) {
    if (json is! Map<String, dynamic>) return null;
    return SellerStats(
      memberSince: DateTime.tryParse(json['member_since']?.toString() ?? '')?.toLocal(),
      completedDeals: (json['completed_deals'] as num?)?.toInt() ?? 0,
      typicalOfferReplyMinutes: (json['typical_offer_reply_minutes'] as num?)?.toInt(),
    );
  }

  final DateTime? memberSince;

  /// Orders the buyer confirmed receiving.
  final int completedDeals;

  /// Median minutes from a buyer's offer to the seller's answer; null until
  /// there are enough answered offers to say.
  final int? typicalOfferReplyMinutes;

  static const List<String> _months = <String>[
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];

  /// "Member since Nov 2026", or null.
  String? get memberSinceLabel {
    final since = memberSince;
    return since == null ? null : 'Member since ${_months[since.month - 1]} ${since.year}';
  }

  /// "5 completed deals", "1 completed deal" or "No completed deals yet".
  String get completedDealsLabel => switch (completedDeals) {
        0 => 'No completed deals yet',
        1 => '1 completed deal',
        _ => '$completedDeals completed deals',
      };

  /// "Usually answers offers within an hour / 3 hours / 2 days". Null when
  /// unknown, or slower than a week: that would not reassure anyone.
  String? get replyLabel {
    final minutes = typicalOfferReplyMinutes;
    if (minutes == null) return null;
    const prefix = 'Usually answers offers within';
    if (minutes <= 60) return '$prefix an hour';
    final hours = (minutes / 60).ceil();
    if (hours < 24) return '$prefix $hours hours';
    final days = (minutes / (60 * 24)).ceil();
    if (days > 7) return null;
    return days == 1 ? '$prefix a day' : '$prefix $days days';
  }
}
