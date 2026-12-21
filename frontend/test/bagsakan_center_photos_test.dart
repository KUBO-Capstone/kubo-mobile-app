import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/features/explore/models/bagsakan_center.dart';
import 'package:frontend/features/explore/widgets/listings_map.dart';
import 'package:frontend/features/explore/widgets/map_result_cards.dart';
import 'package:frontend/shared/widgets/kubo_image.dart';

import 'support/fake_api.dart';

// Bagsakan center photos on the explore map's center cards and pin sheet:
// the admin's photo when the center has one, the center icon when not.

const _photo = 'https://kubo-test.s3.ap-southeast-1.amazonaws.com/bagsakan/0b6f2a1e-5c3d-4e8f-9a7b-1c2d3e4f5a6b.webp?X-Amz-Signature=x';

BagsakanCenter _center(int id, {String? photo}) => BagsakanCenter.fromJson({
      'center_id': id,
      'location_name': 'Center $id',
      'location_label': 'MALOLOS CITY',
      'region_label': 'REGION III',
      'address_line': 'Bulihan',
      'latitude': 14.86 + id / 100,
      'longitude': 120.80,
      'photo_url': photo,
    });

void main() {
  test('a center reads its photo, and has none when the server sends none', () {
    expect(_center(1, photo: _photo).photoUrl, _photo);
    expect(_center(2).photoUrl, isNull);
    expect(_center(3, photo: '').photoUrl, isNull);
  });

  testWidgets('a card shows the center\'s photo, or the center icon without one', (tester) async {
    await FakeApi().run(() async {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(child: BagsakanCards(centers: [_center(1, photo: _photo), _center(2)])),
        ),
      ));
      await tester.pump(const Duration(milliseconds: 50));
    });

    final withPhoto = find.byKey(const ValueKey('bagsakan-card-1'));
    final withoutPhoto = find.byKey(const ValueKey('bagsakan-card-2'));
    expect(tester.widget<KuboImage>(find.descendant(of: withPhoto, matching: find.byType(KuboImage))).source, _photo);
    expect(find.descendant(of: withoutPhoto, matching: find.byType(KuboImage)), findsNothing);
    expect(find.descendant(of: withoutPhoto, matching: find.byIcon(Icons.warehouse_outlined)), findsOneWidget);
    // No stand-in picture any more.
    expect(find.image(const AssetImage('assets/images/Placeholder_img.png')), findsNothing);
  });

  testWidgets('a center\'s pin opens a sheet with its photo', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    await FakeApi().run(() async {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: ListingsMap(
              listings: const [],
              centers: [_center(1, photo: _photo)],
              pinMode: MapPinMode.centers,
              onPinModeChanged: (_) {},
              minimized: false,
              onToggleMinimized: () {},
            ),
          ),
        ),
      ));
      await tester.pump(const Duration(milliseconds: 50));

      await tester.tap(find.descendant(of: find.byType(MarkerLayer), matching: find.byIcon(Icons.warehouse_outlined)));
      await tester.pumpAndSettle();
    });

    final sheet = find.byType(BottomSheet);
    expect(find.descendant(of: sheet, matching: find.text('Center 1')), findsOneWidget);
    expect(tester.widget<KuboImage>(find.descendant(of: sheet, matching: find.byType(KuboImage))).source, _photo);
  });
}
