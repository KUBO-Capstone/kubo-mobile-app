import 'package:flutter/material.dart';

import '../../core/constants/app_colors.dart';
import '../data/trip_estimate.dart';

/// How far the other side of a deal is and about how long the trip takes,
/// with a caution when that is long for fresh produce. Renders nothing
/// without an estimate (no address yet on either side).
class TripEstimateLine extends StatelessWidget {
  const TripEstimateLine({super.key, required this.estimate, required this.otherParty});

  final TripEstimate? estimate;

  /// Who is that far away, as the sentence names them: 'the seller', 'the buyer'.
  final String otherParty;

  static const _amber = Color(0xFFB26A00);

  @override
  Widget build(BuildContext context) {
    final trip = estimate;
    if (trip == null) return const SizedBox.shrink();

    final summary = trip.sameTown
        ? 'In the same town as $otherParty'
        : 'About ${trip.kmLabel} from $otherParty · around ${trip.durationLabel} by road';
    final (String? caution, Color color) = switch (trip.distance) {
      TripDistance.near => (null, AppColors.gray),
      TripDistance.long => ('A long trip for fresh produce. Agree on how it will be packed and kept cool.', _amber),
      TripDistance.far => ('Far away: perishable produce may lose quality on the way.', Colors.redAccent),
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.route_outlined, size: 18, color: caution == null ? AppColors.gray : color),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                summary,
                style: const TextStyle(color: AppColors.gray, fontSize: 14, fontWeight: FontWeight.w500),
              ),
            ),
          ],
        ),
        if (caution != null) ...[
          const SizedBox(height: 6),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.warning_amber_rounded, size: 16, color: color),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(caution, style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w600)),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 4),
        const Padding(
          padding: EdgeInsets.only(left: 24),
          child: Text(
            'Estimate from town locations, not an exact route.',
            style: TextStyle(color: AppColors.gray, fontSize: 11),
          ),
        ),
      ],
    );
  }
}
