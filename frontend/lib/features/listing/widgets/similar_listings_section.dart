import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../shared/data/listing_service.dart';
import '../../../shared/data/synthetic_records.dart';
import '../../../shared/widgets/kubo_listing_card.dart';
import '../../search/screens/search_results_page.dart';

/// "Similar Produce" under the seller on a listing page: a sideways row of
/// other listings like this one (same crop or category, close by, similar
/// price), ranked by the server. Shows nothing while loading, on an error,
/// or when there is nothing similar, so it never leaves an empty gap.
class SimilarListingsSection extends StatefulWidget {
  const SimilarListingsSection({super.key, required this.productId, required this.cropName, this.service});

  final int productId;

  /// The listing's title; "See all" searches for the crop in it.
  final String cropName;

  // Words that do not say which crop it is; the server's similarity ranking
  // drops the same ones (backend/src/services/similar-listings.ts).
  static const Set<String> _noise = {
    'fresh', 'freshly', 'organic', 'local', 'native', 'premium', 'sweet', 'big', 'small', 'large', 'medium',
    'per', 'kilo', 'kilos', 'pack', 'harvest', 'harvested', 'new', 'sale', 'for', 'and', 'the', 'from', 'with',
    // Grade, size and packing words, which often trail the crop ("Tomatoes
    // Grade A", "Onions per sack"), so the last word left is the crop.
    'grade', 'class', 'quality', 'select', 'export', 'jumbo', 'extra', 'size', 'sized', 'ripe', 'whole', 'mixed',
    'assorted', 'box', 'boxes', 'sack', 'sacks', 'bag', 'bags', 'bundle', 'bundles', 'bunch', 'bunches', 'tray',
    'trays', 'crate', 'crates', 'basket', 'baskets', 'piece', 'pieces', 'pcs', 'dozen', 'gram', 'grams', 'packs',
    'kgs', 'farm',
  };

  /// What "See all" searches for: the crop itself, singular, without the
  /// adjectives ("Fresh Lakatan Bananas" → "banana"), so it finds every
  /// listing of it rather than only ones titled the same. The search matches
  /// inside words, so "banana" also finds "Bananas".
  static String seeAllQuery(String cropName) {
    final words = cropName
        .toLowerCase()
        .split(RegExp(r'[^a-zñ]+'))
        .where((word) => word.length >= 3 && !_noise.contains(word))
        .toList();
    if (words.isEmpty) return cropName.trim();
    final word = words.last;
    if (word.length > 4 && word.endsWith('oes')) return word.substring(0, word.length - 2);
    if (word.length > 3 && word.endsWith('s') && !word.endsWith('ss')) return word.substring(0, word.length - 1);
    return word;
  }

  /// Injected in tests.
  final ListingService? service;

  /// Width of one card in the row (and so of its square photo).
  static const double cardWidth = 150;

  /// Height under the photo for the card's name, price and seller lines.
  static const double textRoom = 76;

  @override
  State<SimilarListingsSection> createState() => _SimilarListingsSectionState();
}

class _SimilarListingsSectionState extends State<SimilarListingsSection> {
  late final ListingService _service = widget.service ?? ListingService();
  List<SyntheticListingRecord> _listings = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(SimilarListingsSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.productId != widget.productId) _load();
  }

  @override
  void dispose() {
    if (widget.service == null) _service.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final listings = await _service.fetchSimilar(widget.productId);
      if (mounted) setState(() => _listings = listings);
    } catch (error) {
      // Only a suggestion: the page is complete without it.
      debugPrint('Similar listings failed: $error');
    }
  }

  /// Every listing of this crop, as a search.
  void _seeAll() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SearchResultsPage(query: SimilarListingsSection.seeAllQuery(widget.cropName)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_listings.isEmpty) return const SizedBox.shrink();
    const width = SimilarListingsSection.cardWidth;
    // The card is a square photo over three short lines; leave the lines
    // room that grows with the phone's text size, so they never overflow.
    final height = width + MediaQuery.textScalerOf(context).scale(SimilarListingsSection.textRoom);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 20, right: 8),
          child: Row(
            children: [
              const Expanded(
                child: Text(
                  'Similar Produce',
                  style: TextStyle(color: AppColors.black, fontSize: 16, fontWeight: FontWeight.w800),
                ),
              ),
              TextButton(
                onPressed: _seeAll,
                style: TextButton.styleFrom(foregroundColor: AppColors.green),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('See all', style: TextStyle(fontWeight: FontWeight.w700)),
                    Icon(Icons.chevron_right_rounded, size: 20),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 4),
        SizedBox(
          height: height,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            itemCount: _listings.length,
            separatorBuilder: (_, __) => const SizedBox(width: 12),
            itemBuilder: (_, index) => SizedBox(
              width: width,
              child: KuboListingCard(listing: _listings[index]),
            ),
          ),
        ),
      ],
    );
  }
}
