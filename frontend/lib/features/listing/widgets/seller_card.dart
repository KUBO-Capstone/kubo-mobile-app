import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../shared/data/synthetic_records.dart';
import '../../../shared/widgets/kubo_avatar.dart';
import '../../../shared/widgets/kubo_star_rating.dart';
import '../../profile/screens/profile_page.dart';
import '../../reviews/screens/produce_reviews_page.dart';

/// Seller box on the listing page. Tapping it opens the seller's profile;
/// mock records carry no seller id, so for them the box is static.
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

  // The grower's rating across everything they sell, under the crop one.
  String get _sellerLine {
    final rating = listing.sellerRating;
    final count = listing.sellerReviewCount;
    if (rating == null || count == 0) return 'No seller reviews yet';
    return 'Seller rating ${rating.toStringAsFixed(1)} · $count review${count == 1 ? '' : 's'}';
  }

  @override
  Widget build(BuildContext context) {
    final canOpen = listing.sellerId != null;

    return Material(
      color: AppColors.softBackground,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: canOpen ? () => _openSellerProfile(context) : null,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.border),
          ),
          child: Row(
            children: [
              // The seller's photo, or the person icon when they have none.
              KuboAvatar(
                photoUrl: listing.sellerPhotoUrl,
                size: 52,
                background: AppColors.white,
                iconColor: AppColors.green,
                borderRadius: BorderRadius.circular(16),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      listing.sellerLabel,
                      style: const TextStyle(
                        color: AppColors.black,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    if (canOpen) ...[
                      // How buyers rated this grower's crop, right under the
                      // name; a tap shows those reviews. Its own node with
                      // its own tap, so a screen reader can open the reviews
                      // apart from the card's tap (the seller's profile).
                      Semantics(
                        container: true,
                        label: listing.produceReviewCount == 0
                            ? 'No ${listing.title} reviews yet'
                            : '${listing.title} rated ${listing.produceRating?.toStringAsFixed(1)} '
                                'from ${listing.produceReviewCount} reviews',
                        button: listing.productId != null,
                        onTap: listing.productId == null ? null : () => _openProduceReviews(context),
                        excludeSemantics: true,
                        child: KuboRatingLine(
                          average: listing.produceRating,
                          count: listing.produceReviewCount,
                          onTap: listing.productId == null ? null : () => _openProduceReviews(context),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _sellerLine,
                        style: const TextStyle(color: AppColors.gray, fontSize: 11),
                      ),
                    ] else
                      const Text(
                        'Verified Local Grower',
                        style: TextStyle(
                          color: AppColors.gray,
                          fontSize: 13,
                        ),
                      ),
                  ],
                ),
              ),
              if (canOpen)
                const Icon(
                  Icons.arrow_forward_ios_rounded,
                  size: 16,
                  color: AppColors.gray,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
