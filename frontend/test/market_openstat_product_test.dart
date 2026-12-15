import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/features/market/providers/market_product_controller.dart';
import 'package:frontend/features/market/screens/market_product_page.dart';
import 'package:frontend/features/market/widgets/market_price_map.dart';
import 'package:frontend/shared/data/market_service.dart';

import 'support/fake_api.dart';

// A commodity's page: region, province and city prices are PSA OpenSTAT's,
// single markets are DA's, and DA fills in where OpenSTAT has nothing.

const _ncr = 'National Capital Region';
const _r3 = 'Central Luzon';
const _nir = 'Negros Island Region';

Map<String, Object?> _psa(String level, String region, String regionName, String name, double price, {double? lat, double? lng}) => {
      'area_level': level,
      'area_code': '$level:$name',
      'area_name': name,
      'region': region,
      'region_name': regionName,
      'latitude': lat,
      'longitude': lng,
      'as_of': '2026-11-01',
      'avg_price': price,
      'change_pct_mom': -3.5,
    };

Map<String, Object?> _da(String type, String region, String regionName, String name, double price, {int markets = 1, String? city, double? lat, double? lng}) => {
      'region': region,
      'region_name': regionName,
      'area_type': type,
      'province_city': name,
      'city': city,
      'province': city == null ? null : 'X',
      'latitude': lat,
      'longitude': lng,
      'avg_price': price,
      'lowest_price': price,
      'highest_price': price,
      'sample_size': markets,
      'unit_measurement': 'kg',
      'as_of': '2026-12-03',
      'source': 'da-bantay-presyo',
      'change_pct': 2,
    };

final _series = {'source': 'psa-openstat', 'price_type': 'retail', 'dataset': 'psa:2M/2018NEW/0042M4ARN05', 'national_avg': 111.14, 'change_pct_mom': -3.5, 'as_of': '2026-11-01'};

final _json = {
  'market_product_id': 4,
  'name': 'Ampalaya',
  'classification': 'Food Products',
  'groups': ['Vegetable'],
  'category': 'Lowland Vegetables',
  'unit_measurement': 'kg',
  'as_of': '2026-12-03',
  'source': 'da-bantay-presyo',
  'nationwide_avg': 95.66,
  'change_pct': 1,
  'highest_price': 200,
  'lowest_price': 40,
  'areas': [
    _da('region', 'Region III', _r3, '', 104.95, markets: 2, lat: 15.4, lng: 120.7),
    _da('region', 'BARMM', 'Bangsamoro', '', 60, markets: 1, lat: 7, lng: 124),
    _da('region', 'NCR', _ncr, '', 106.76, markets: 3, lat: 14.6, lng: 121),
  ],
  'markets': [
    _da('market', 'Region III', _r3, 'Pampang Market', 110, city: 'Angeles'),
    _da('market', 'Region III', _r3, 'Tarlac Public Market', 100, city: 'Tarlac City'),
    _da('market', 'BARMM', 'Bangsamoro', 'Barter Market', 60),
    _da('market', 'NCR', _ncr, 'Paco Market', 90, city: 'Manila', lat: 14.58, lng: 120.99),
    _da('market', 'NCR', _ncr, 'Quinta Market', 100, city: 'Manila', lat: 14.6, lng: 120.98),
    _da('market', 'NCR', _ncr, 'Pasay Market', 130, city: 'Pasay', lat: 14.54, lng: 121),
  ],
  'series': [_series],
  'series_areas': [
    {
      ..._series,
      'areas': [
        _psa('national', 'Philippines', 'Philippines', 'Philippines', 111.14),
        _psa('region', 'NCR', _ncr, _ncr, 140, lat: 14.6, lng: 121),
        _psa('region', 'Region III', _r3, _r3, 111.93, lat: 15.4, lng: 120.7),
        _psa('province', 'Region III', _r3, 'Bulacan', 120.63, lat: 14.8, lng: 120.9),
        _psa('city', 'Region III', _r3, 'Angeles City', 75.42, lat: 15.14, lng: 120.59),
        _psa('region', 'NIR', _nir, _nir, 99, lat: 10, lng: 123),
      ],
    },
  ],
};

void main() {
  group('putting the two sources together', () {
    final product = MarketProductDetail.fromJson(_json);

    test("regions are OpenSTAT's, DA filling in the missing one, in region order", () {
      expect(
        product.areas.map((a) => (a.region, a.avgPrice, a.source, a.sampleSize)),
        [
          ('Region III', 111.93, marketSourcePsa, 2),
          ('NCR', 140.0, marketSourcePsa, 3),
          ('BARMM', 60.0, marketSourceDa, 1),
          // OpenSTAT has this region; DA has no market there.
          ('NIR', 99.0, marketSourcePsa, 0),
        ],
      );
      expect([product.highestPrice, product.lowestPrice], [140, 99]);
    });

    test("cities and provinces are OpenSTAT's; NCR's are averages of DA's markets", () {
      expect(product.placesIn(_r3).map((p) => (p.provinceCity, p.level, p.avgPrice)), [
        ('Angeles City', MarketAreaLevel.city, 75.42),
        ('Bulacan', MarketAreaLevel.province, 120.63),
      ]);
      expect(product.placesIn(_ncr).map((p) => (p.provinceCity, p.avgPrice, p.source, p.sampleSize)), [
        ('Manila', 95.0, marketSourceDa, 2),
        ('Pasay', 130.0, marketSourceDa, 1),
      ]);
      expect(product.placesIn('Bangsamoro'), isEmpty);
    });

    test("a city is found under DA's spelling of it", () {
      expect(product.cityPrice(_r3, 'Angeles')?.avgPrice, 75.42);
      expect(product.cityPrice(_r3, 'Tarlac City'), isNull);
    });

    test('a server that sends only DA prices still works', () {
      final old = MarketProductDetail.fromJson({..._json}
        ..remove('series')
        ..remove('series_areas'));
      expect(old.isMonthly, isFalse);
      expect(old.areas.map((a) => a.avgPrice), [104.95, 106.76, 60]);
      expect([old.nationwideAvg, old.highestPrice], [95.66, 200]);
      expect(old.placesIn(_r3).map((p) => p.provinceCity), ['Angeles', 'Tarlac City']);
    });
  });

  group('the page', () {
    Future<void> open(WidgetTester tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await FakeApi({'GET /market/products/4': (_) => _json}).run(() async {
        await tester.pumpWidget(const MaterialApp(home: MarketProductPage(productId: 4, productName: 'Ampalaya')));
        await tester.pump(const Duration(milliseconds: 50));
      });
      await tester.pump(const Duration(milliseconds: 50));
    }

    testWidgets('the dashboard has no classification, and marks the region DA fills in', (tester) async {
      await open(tester);
      expect(find.textContaining('Classification', findRichText: true), findsNothing);
      expect(find.textContaining('Fruit Vegetables', findRichText: true), findsOneWidget);
      expect(find.text('as of Nov 2026'), findsOneWidget);
      expect(find.text('111.93'), findsOneWidget);
      expect(find.text('BARMM *'), findsOneWidget);
      expect(find.text('—'), findsWidgets);
      expect(find.textContaining('* No OpenSTAT price for this region'), findsOneWidget);
    });

    testWidgets("a region's markets are DA's, under the city's OpenSTAT price", (tester) async {
      await open(tester);
      await tester.tap(find.text('2 markets'));
      await tester.pumpAndSettle();
      expect(find.text('Ampalaya · 2 markets · DA Bantay Presyo, Dec 3, 2026'), findsOneWidget);
      expect(find.text('₱110 / kg'), findsOneWidget);
      expect(find.text('OpenSTAT ₱75.42'), findsOneWidget);
    });

    testWidgets('the map pins cities first, then markets on request', (tester) async {
      await open(tester);
      await FakeApi().run(() async {
        await tester.tap(find.text('Map'));
        await tester.pump(const Duration(milliseconds: 50));
      });
      MarketPriceMap map() => tester.widget<MarketPriceMap>(find.byType(MarketPriceMap));
      // Opens on NCR.
      expect(map().selectedRegionName, _ncr);
      expect(map().areas.map((a) => a.provinceCity), ['Manila', 'Pasay']);
      expect(find.textContaining('City Avg. Price', findRichText: true), findsOneWidget);
      // To the right of the region dropdown, on its row.
      final region = tester.getRect(find.byType(DropdownButton<String?>));
      final layers = find.byType(DropdownButton<MarketMapLayer>);
      expect(tester.getRect(layers).left, greaterThanOrEqualTo(region.right));
      expect(tester.getRect(layers).center.dy, closeTo(region.center.dy, 1));

      Future<void> pick(String option) async {
        await tester.tap(layers);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        await tester.tap(find.text(option).last);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
      }

      await pick('Markets');
      expect(map().areas.map((a) => a.provinceCity), ['Paco Market', 'Quinta Market', 'Pasay Market']);
      await pick('Cities');
      expect(map().areas.map((a) => a.provinceCity), ['Manila', 'Pasay']);

      // All Regions has one pin per region: nothing to choose.
      tester.widget<DropdownButton<String?>>(find.byType(DropdownButton<String?>)).onChanged!(null);
      await tester.pump(const Duration(milliseconds: 50));
      expect(tester.widget<DropdownButton<MarketMapLayer>>(layers).onChanged, isNull);
      expect(tester.takeException(), isNull);
    });

    test('a layer with nothing to pin shows the region and says why', () async {
      final controller = await FakeApi({'GET /market/products/4': (_) => _json}).run(() async {
        final controller = MarketProductController(productId: 4);
        await controller.load();
        return controller;
      });
      controller.selectRegion(_r3);
      expect(controller.visibleAreas.map((a) => a.provinceCity), ['Angeles City', 'Bulacan']);
      expect(controller.mapNote, isNull);

      controller.showLayer(MarketMapLayer.markets);
      expect(controller.visibleAreas.single.isRegion, isTrue);
      expect(controller.mapNote, contains('no map location'));

      controller.selectRegion(_nir);
      expect(controller.mapNote, contains('no markets here'));

      controller.selectRegion(null);
      expect(controller.visibleAreas, hasLength(4));
      expect(controller.mapNote, isNull);
    });
  });
}
