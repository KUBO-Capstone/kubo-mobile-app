import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/shared/data/synthetic_records.dart';
import 'package:frontend/shared/data/trip_estimate.dart';
import 'package:frontend/shared/widgets/trip_estimate_line.dart';

// About how far the seller is: read from the listing, worded, and a caution
// when the trip is long for fresh produce.
void main() {
  group('TripEstimate', () {
    test('reads the server field and leaves it out when there is none', () {
      final listing = SyntheticListingRecord.fromJson({
        'product_id': 8,
        'crop_name': 'Mango',
        'trip_estimate': {'km': 12.4, 'minutes': 21, 'same_town': false},
      });
      expect(listing.tripEstimate?.km, 12.4);
      expect(listing.tripEstimate?.minutes, 21);

      expect(SyntheticListingRecord.fromJson({'product_id': 8, 'trip_estimate': null}).tripEstimate, isNull);
      expect(SyntheticListingRecord.fromJson({'product_id': 8}).tripEstimate, isNull);
    });

    test('rounds so an estimate does not look exact', () {
      expect(const TripEstimate(km: 4.46, minutes: 8).kmLabel, '4.5 km');
      expect(const TripEstimate(km: 27.6, minutes: 47).kmLabel, '28 km');
      expect(const TripEstimate(km: 1, minutes: 2).durationLabel, '5 min');
      expect(const TripEstimate(km: 27.6, minutes: 47).durationLabel, '45 min');
      expect(const TripEstimate(km: 67, minutes: 115).durationLabel, '2 hr');
      expect(const TripEstimate(km: 60, minutes: 100).durationLabel, '1 hr 45 min');
    });

    test('near, long and far', () {
      expect(const TripEstimate(km: 25, minutes: 43).distance, TripDistance.near);
      expect(const TripEstimate(km: 0, minutes: 0, sameTown: true).distance, TripDistance.near);
      expect(const TripEstimate(km: 67, minutes: 115).distance, TripDistance.long);
      expect(const TripEstimate(km: 256, minutes: 439).distance, TripDistance.far);
    });
  });

  group('TripEstimateLine', () {
    Future<void> show(WidgetTester tester, TripEstimate? estimate) => tester.pumpWidget(
          MaterialApp(
            home: Scaffold(body: TripEstimateLine(estimate: estimate, otherParty: 'you')),
          ),
        );

    testWidgets('a short trip is a plain line with no caution', (tester) async {
      await show(tester, const TripEstimate(km: 12.4, minutes: 21));
      expect(find.text('About 12 km from you'), findsOneWidget);
      expect(find.textContaining('by road'), findsNothing);
      expect(find.textContaining('Estimate from town'), findsNothing);
      expect(find.byIcon(Icons.warning_amber_rounded), findsNothing);
    });

    testWidgets('the same town says so instead of a distance', (tester) async {
      await show(tester, const TripEstimate(km: 0, minutes: 0, sameTown: true));
      expect(find.text('In the same town as you'), findsOneWidget);
    });

    testWidgets('a long or far trip comes with a caution', (tester) async {
      await show(tester, const TripEstimate(km: 67, minutes: 115));
      expect(find.textContaining('packed and kept cool'), findsOneWidget);

      await show(tester, const TripEstimate(km: 256, minutes: 439));
      expect(find.textContaining('may lose quality on the way'), findsOneWidget);
    });

    testWidgets('nothing without an estimate', (tester) async {
      await show(tester, null);
      expect(find.byType(Text), findsNothing);
    });
  });
}
