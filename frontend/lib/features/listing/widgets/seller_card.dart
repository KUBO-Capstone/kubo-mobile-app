import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../l10n/l10n.dart';
import '../../../shared/data/seller_stats.dart';
import '../../../shared/data/synthetic_records.dart';
import '../../../shared/widgets/kubo_avatar.dart';
import '../../../shared/widgets/kubo_star_rating.dart';
import '../../profile/screens/profile_page.dart';
import '../../reviews/screens/produce_reviews_page.dart';

/// "Sold By" section on the listing page, laid straight on the page with no
/// box: the seller (a tap opens their profile), then two labelled ratings
/// side by side, the seller's across everything they sell and this crop's
/// own (a tap shows its reviews). Mock records carry no seller id, so for
/// them the section is static and shows no ratings.
class SellerCard extends StatelessWidget {
  const SellerCard({super.key, required this.listing});

  final SyntheticListingRecord listing;

  void _openSellerProfile(BuildContext context) {
    final sellerId = listing.sellerId;
    if (sellerId == null) {
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder:
            (_) => ProfilePage.forSeller(
              sellerId: sellerId,
              sellerName: listing.sellerLabel,
              locationLabel: listing.locationLabel,
            ),
      ),
    );
  }

  void _openProduceReviews(BuildContext context) {
    final productId = listing.productId;
    if (productId == null) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ProduceReviewsPage(
          productId: productId,
          cropName: listing.title,
          sellerName: listing.sellerLabel,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final canOpen = listing.sellerId != null;
    final canOpenReviews = listing.productId != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          tr('Sold By'),
          style: TextStyle(
            color: AppColors.black,
            fontSize: 16,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 8),
        InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: canOpen ? () => _openSellerProfile(context) : null,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              children: [
                // The seller's photo, or the person icon when they have none.
                KuboAvatar(
                  photoUrl: listing.sellerPhotoUrl,
                  size: 52,
                  background: AppColors.softBackground,
                  iconColor: AppColors.green,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        listing.sellerLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppColors.black,
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          const Icon(Icons.location_on_outlined, size: 14, color: AppColors.gray),
                          const SizedBox(width: 3),
                          Flexible(
                            child: Text(
                              canOpen ? listing.locationLabel : tr('Verified Local Grower'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: AppColors.gray, fontSize: 13),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                if (canOpen) ...[
                  const SizedBox(width: 8),
                  Text(
                    tr('View Profile'),
                    style: TextStyle(
                      color: AppColors.green,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const Icon(Icons.chevron_right_rounded, size: 20, color: AppColors.green),
                ],
              ],
            ),
          ),
        ),
        if (canOpen) ...[
          const SizedBox(height: 4),
          // Two equal halves, each rating centered in its own.
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: _RatingStat(
                    label: tr('Seller rating'),
                    average: listing.sellerRating,
                    count: listing.sellerReviewCount,
                    semanticsLabel: listing.sellerReviewCount == 0 || listing.sellerRating == null
                        ? tr('No seller reviews yet')
                        : tr('Seller rated {amount} ' 'from {sellerReviewCount} reviews', {'amount': listing.sellerRating!.toStringAsFixed(1), 'sellerReviewCount': listing.sellerReviewCount}),
                  ),
                ),
                const VerticalDivider(width: 24, thickness: 1, color: AppColors.border),
                Expanded(
                  // Its own node with its own tap, so a screen reader can
                  // open the crop's reviews apart from the seller's profile.
                  child: _RatingStat(
                    label: tr('Rating for {title}', {'title': listing.title}),
                    average: listing.produceRating,
                    count: listing.produceReviewCount,
                    semanticsLabel: listing.produceReviewCount == 0 || listing.produceRating == null
                        ? tr('No {title} reviews yet', {'title': listing.title})
                        : tr('{title} rated {amount} ' 'from {produceReviewCount} reviews', {'title': listing.title, 'amount': listing.produceRating!.toStringAsFixed(1), 'produceReviewCount': listing.produceReviewCount}),
                    onTap: canOpenReviews ? () => _openProduceReviews(context) : null,
                  ),
                ),
              ],
            ),
          ),
          ..._trustLines(listing.sellerStats),
        ],
      ],
    );
  }

  // How long they have been on Kubo, deals seen through, how fast they
  // answer offers: arrives with the listing's own fetch, a moment after
  // the page opens.
  List<Widget> _trustLines(SellerStats? stats) {
    if (stats == null) return const [];
    final lines = <(IconData, String)>[
      if (stats.memberSinceLabel case final since?) (Icons.calendar_month_outlined, since),
      (Icons.handshake_outlined, stats.completedDealsLabel),
      if (stats.replyLabel case final reply?) (Icons.schedule_rounded, reply),
    ];
    return [
      const SizedBox(height: 14),
      for (final (icon, text) in lines)
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Row(
            children: [
              Icon(icon, size: 18, color: AppColors.green),
              const SizedBox(width: 8),
              Expanded(
                child: Text(text, style: const TextStyle(color: AppColors.black, fontSize: 13)),
              ),
            ],
          ),
        ),
    ];
  }
}

/// A small heading ("Seller rating") over the stars and review count, so
/// each rating says what it is about.
class _RatingStat extends StatelessWidget {
  const _RatingStat({
    required this.label,
    required this.average,
    required this.count,
    required this.semanticsLabel,
    this.onTap,
  });

  final String label;
  final double? average;
  final int count;
  final String semanticsLabel;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final content = Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: AppColors.gray, fontSize: 12),
          ),
          const SizedBox(height: 3),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Shrinks rather than overflows on a narrow phone or large text.
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: KuboRatingLine(average: average, count: count),
                ),
              ),
              if (onTap != null)
                const Icon(Icons.chevron_right_rounded, size: 18, color: AppColors.gray),
            ],
          ),
        ],
      ),
    );
    return Semantics(
      container: true,
      label: semanticsLabel,
      button: onTap != null,
      onTap: onTap,
      excludeSemantics: true,
      child: onTap == null
          ? content
          : InkWell(onTap: onTap, borderRadius: BorderRadius.circular(8), child: content),
    );
  }
}
