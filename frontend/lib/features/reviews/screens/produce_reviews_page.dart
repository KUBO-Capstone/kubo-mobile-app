import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../l10n/l10n.dart';
import '../../../shared/data/review_service.dart';
import '../../../shared/widgets/kubo_back_button.dart';
import '../widgets/rating_summary_card.dart';
import '../widgets/review_card.dart';

/// What buyers said about one grower's [cropName], opened from the rating
/// under the grower's name on a listing. Covers every listing of that crop
/// the grower has had, not only this one.
class ProduceReviewsPage extends StatefulWidget {
  const ProduceReviewsPage({
    super.key,
    required this.productId,
    required this.cropName,
    required this.sellerName,
    this.service,
  });

  final int productId;
  final String cropName;
  final String sellerName;

  /// Injected in tests.
  final ReviewService? service;

  @override
  State<ProduceReviewsPage> createState() => _ProduceReviewsPageState();
}

class _ProduceReviewsPageState extends State<ProduceReviewsPage> {
  late final ReviewService _service = widget.service ?? ReviewService();
  UserReviews? _reviews;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    if (widget.service == null) _service.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final reviews = await _service.fetchProduceReviews(widget.productId);
      if (mounted) setState(() => _reviews = reviews);
    } catch (error) {
      if (!mounted) return;
      final message = error.toString().replaceFirst('Exception: ', '');
      if (_reviews == null) {
        // Nothing to show yet: the page becomes the error, with Try Again.
        setState(() => _error = message);
      } else {
        // A pull-to-refresh that failed keeps the reviews already shown.
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('Could not refresh the reviews. {message}', {'message': message}))));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.white,
      appBar: AppBar(
        backgroundColor: AppColors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
        leading: const KuboBackButton(),
        title: Text(
          tr('{name} REVIEWS', {'name': widget.cropName.toUpperCase()}),
          style: const TextStyle(color: AppColors.black, fontSize: 14, fontWeight: FontWeight.w700, letterSpacing: 1.2),
        ),
      ),
      body: RefreshIndicator(
        color: AppColors.green,
        onRefresh: _load,
        child: _buildBody(),
      ),
    );
  }

  Widget _buildBody() {
    final reviews = _reviews;
    final error = _error;
    if (reviews == null && error == null) {
      return const Center(child: CircularProgressIndicator(color: AppColors.green));
    }
    if (reviews == null) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(24),
        children: [
          Text(error!, textAlign: TextAlign.center, style: const TextStyle(color: AppColors.gray)),
          const SizedBox(height: 12),
          Center(child: TextButton(onPressed: _load, child: Text(tr('Try Again')))),
        ],
      );
    }
    final header = <Widget>[
      Text(
        tr("{sellerName}'s {cropName}, as rated by buyers", {'sellerName': widget.sellerName, 'cropName': widget.cropName}),
        style: const TextStyle(color: AppColors.gray, fontSize: 13),
      ),
      const SizedBox(height: 12),
      RatingSummaryCard(summary: reviews.summary),
      const SizedBox(height: 12),
      if (reviews.reviews.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 24),
          child: Text(
            tr('No reviews for {cropName} yet.', {'cropName': widget.cropName}),
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.gray, fontSize: 14),
          ),
        ),
    ];
    // Built as they scroll into view, review photos included.
    return ListView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      itemCount: header.length + reviews.reviews.length,
      itemBuilder: (context, index) => index < header.length
          ? header[index]
          : ReviewCard(review: reviews.reviews[index - header.length], showProduct: false),
    );
  }
}
