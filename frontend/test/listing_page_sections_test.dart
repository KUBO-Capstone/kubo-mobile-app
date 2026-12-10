import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/features/listing/widgets/expandable_description.dart';
import 'package:frontend/features/listing/widgets/seller_card.dart';
import 'package:frontend/features/listing/widgets/similar_listings_section.dart';
import 'package:frontend/shared/data/listing_service.dart';
import 'package:frontend/shared/data/seller_stats.dart';
import 'package:frontend/shared/data/synthetic_records.dart';
import 'package:frontend/shared/widgets/kubo_listing_card.dart';

import 'support/fake_api.dart';

// The seller section and the "Similar Produce" row under it on a listing.

Map<String, Object?> _listingJson(int id, String name, {Map<String, Object?> extra = const {}}) => {
      'product_id': id,
      'seller_id': 3,
      'crop_name': name,
      'base_price': 80,
      'unit_measurement': 'kg',
      'available_quantity': 5,
      'status': 'available',
      'seller_name': 'Grower One',
      'location_label': 'BAGUIO CITY',
      'region_label': 'CAR',
      'images': <String>[],
      ...extra,
    };

Widget _page(Widget child) => MaterialApp(home: Scaffold(body: SingleChildScrollView(child: child)));

void main() {
  group('seller section', () {
    testWidgets('trust signals: member since, completed deals, reply time', (tester) async {
      final listing = SyntheticListingRecord.fromJson(_listingJson(9, 'Tomatoes', extra: {
        'seller_stats': {
          'member_since': '2025-03-14T02:00:00.000Z',
          'completed_deals': 12,
          'typical_offer_reply_minutes': 95,
        },
      }));
      await tester.pumpWidget(_page(Padding(padding: const EdgeInsets.all(20), child: SellerCard(listing: listing))));

      expect(find.text('Member since Mar 2025'), findsOneWidget);
      expect(find.text('12 completed deals'), findsOneWidget);
      expect(find.text('Usually answers offers within 2 hours'), findsOneWidget);
    });

    test('trust signal wording', () {
      expect(const SellerStats(completedDeals: 1).completedDealsLabel, '1 completed deal');
      expect(const SellerStats().completedDealsLabel, 'No completed deals yet');
      expect(const SellerStats(typicalOfferReplyMinutes: 40).replyLabel, 'Usually answers offers within an hour');
      expect(const SellerStats(typicalOfferReplyMinutes: 60 * 30).replyLabel, 'Usually answers offers within 2 days');
      // Slower than a week says nothing reassuring, so it is left out.
      expect(const SellerStats(typicalOfferReplyMinutes: 60 * 24 * 9).replyLabel, isNull);
      expect(const SellerStats().replyLabel, isNull);
    });

    testWidgets('each rating says what it rates, so none reads as a contradiction', (tester) async {
      final listing = SyntheticListingRecord.fromJson(_listingJson(9, 'Tomatoes', extra: {
        'seller_rating': 4.8,
        'seller_review_count': 6,
        'produce_review_count': 0,
      }));
      await tester.pumpWidget(_page(Padding(padding: const EdgeInsets.all(20), child: SellerCard(listing: listing))));

      expect(find.text('Sold By'), findsOneWidget);
      expect(find.text('Seller rating'), findsOneWidget);
      // Each is centered in its half of the section.
      final section = tester.getRect(find.byType(SellerCard));
      final seller = tester.getCenter(find.text('Seller rating')).dx;
      final crop = tester.getCenter(find.text('Rating for Tomatoes')).dx;
      expect(seller - section.left, moreOrLessEquals(section.right - crop, epsilon: 1));
      expect(tester.getCenter(find.byType(VerticalDivider)).dx, moreOrLessEquals(section.center.dx, epsilon: 1));
      expect(find.text('4.8'), findsOneWidget);
      expect(find.text(' · 6 reviews'), findsOneWidget);
      // The crop's own count, headed by the crop, apart from the seller's.
      expect(find.text('Rating for Tomatoes'), findsOneWidget);
      expect(find.text('No reviews yet'), findsOneWidget);
      expect(find.text('View Profile'), findsOneWidget);
      expect(find.bySemanticsLabel('No Tomatoes reviews yet'), findsOneWidget);
    });
  });

  group('description', () {
    testWidgets('a long one folds to four lines with Read more; a short one does not', (tester) async {
      final long = List.filled(40, 'Freshly picked this morning from our farm.').join(' ');
      await tester.pumpWidget(_page(Padding(
        padding: const EdgeInsets.all(20),
        child: Column(children: [ExpandableDescription(text: long), const ExpandableDescription(text: 'Sweet.')]),
      )));

      expect(find.text('Read more'), findsOneWidget);
      final folded = tester.getSize(find.text(long)).height;

      await tester.tap(find.text('Read more'));
      await tester.pumpAndSettle();
      expect(find.text('Show less'), findsOneWidget);
      expect(tester.getSize(find.text(long)).height, greaterThan(folded));

      await tester.ensureVisible(find.text('Show less'));
      await tester.tap(find.text('Show less'));
      await tester.pumpAndSettle();
      expect(tester.getSize(find.text(long)).height, folded);
    });
  });

  group('similar produce', () {
    test('See all searches for the crop, not the whole title', () {
      expect(SimilarListingsSection.seeAllQuery('Fresh Lakatan Bananas'), 'banana');
      expect(SimilarListingsSection.seeAllQuery('TOMATOES (per kilo)'), 'tomato');
      expect(SimilarListingsSection.seeAllQuery('Ampalaya'), 'ampalaya');
      expect(SimilarListingsSection.seeAllQuery('Ok'), 'Ok');
      // Grade and packing words after the crop are not the crop.
      expect(SimilarListingsSection.seeAllQuery('Tomatoes Grade A'), 'tomato');
      expect(SimilarListingsSection.seeAllQuery('Red Onions per sack (10 kgs)'), 'onion');
    });

    testWidgets('shows the listings the server ranked, in its order', (tester) async {
      final api = FakeApi({
        'GET /products/9/similar': (_) => [_listingJson(12, 'Cherry Tomatoes'), _listingJson(15, 'Eggplant')],
      });
      final service = ListingService(client: api.client);
      await tester.pumpWidget(_page(SimilarListingsSection(productId: 9, cropName: 'Tomatoes', service: service)));
      await tester.pumpAndSettle();

      expect(find.text('Similar Produce'), findsOneWidget);
      expect(find.byType(KuboListingCard), findsNWidgets(2));
      expect(
        tester.getTopLeft(find.text('Cherry Tomatoes')).dx,
        lessThan(tester.getTopLeft(find.text('Eggplant')).dx),
      );
      expect(api.requests.single.url.queryParameters['limit'], '10');
    });

    testWidgets('leaves no gap when there is nothing similar or the call fails', (tester) async {
      for (final api in [
        FakeApi({'GET /products/9/similar': (_) => <Object>[]}),
        FakeApi(), // 404
      ]) {
        await tester.pumpWidget(_page(SimilarListingsSection(
          key: UniqueKey(),
          productId: 9,
          cropName: 'Tomatoes',
          service: ListingService(client: api.client),
        )));
        await tester.pumpAndSettle();
        expect(find.text('Similar Produce'), findsNothing);
        expect(tester.getSize(find.byType(SimilarListingsSection)).height, 0);
      }
    });
  });
}
