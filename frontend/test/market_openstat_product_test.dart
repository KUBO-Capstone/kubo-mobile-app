import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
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

// The same commodity with the places the price service adds: each market's
// town centre and OpenSTAT province, and the province of OpenSTAT's cities.
const _pampanga = {'code': 'prov:3:pampanga', 'name': 'Pampanga', 'region_code': 'r3'};
const _nuevaEcija = {'code': 'prov:3:nueva-ecija', 'name': 'Nueva Ecija', 'region_code': 'r3'};
const _negrosOcc = {'code': 'prov:18:negros-occidental', 'name': 'Negros Occidental', 'region_code': 'nir'};
const _westernVisayas = 'Western Visayas';

Map<String, Object?> _townMarket(String region, String regionName, String name, double price, String city, Map<String, Object?> province, {double? lat = 15}) => {
      ..._da('market', region, regionName, name, price, city: city),
      'province': province['name'],
      'province_area': province,
      'city_latitude': lat,
      'city_longitude': lat == null ? null : 121.0,
    };

Map<String, Object?> _withTowns({bool nirRegion = true}) => {
      ..._json,
      'areas': [
        {..._da('region', 'Region III', _r3, '', 104.95, markets: 4, lat: 15.4, lng: 120.7), 'area_code': 'r3'},
        {..._da('region', 'Region VI', _westernVisayas, '', 80, markets: 1, lat: 11, lng: 122.5), 'area_code': 'r6'},
        {..._da('region', 'NCR', _ncr, '', 106.76, markets: 1, lat: 14.6, lng: 121), 'area_code': 'ncr'},
      ],
      'markets': [
        _townMarket('Region III', _r3, 'Pampang Market', 110, 'Angeles', _pampanga),
        _townMarket('Region III', _r3, 'Guagua Public Market', 90, 'Guagua', _pampanga),
        _townMarket('Region III', _r3, 'Guagua New Market', 100, 'Guagua', _pampanga),
        _townMarket('Region III', _r3, 'Gapan Market', 70, 'Gapan City', _nuevaEcija),
        _da('market', 'Region III', _r3, 'Banbam Public Market', 65),
        _townMarket('Region VI', _westernVisayas, 'Silay Market', 80, 'Silay City', _negrosOcc),
        _da('market', 'NCR', _ncr, 'Paco Market', 90, city: 'Manila', lat: 14.58, lng: 120.99),
      ],
      'series_areas': [
        {
          ..._series,
          'areas': [
            {..._psa('region', 'Region III', _r3, _r3, 111.93, lat: 15.4, lng: 120.7), 'area_code': 'r3'},
            _psa('province', 'Region III', _r3, 'Bulacan', 120.63, lat: 14.8, lng: 120.9),
            {..._psa('province', 'Region III', _r3, 'Pampanga', 99, lat: 15.05, lng: 120.6), 'area_code': 'prov:3:pampanga'},
            {..._psa('city', 'Region III', _r3, 'Angeles City', 75.42, lat: 15.14, lng: 120.59), 'province_area': _pampanga},
            if (nirRegion) {..._psa('region', 'NIR', _nir, _nir, 99, lat: 10, lng: 123), 'area_code': 'nir'},
          ],
        },
      ],
    };

void _pick(WidgetTester tester, String dropdown, String? value) => tester
    .widget<DropdownButton<String?>>(find.descendant(of: find.byKey(Key(dropdown)), matching: find.byType(DropdownButton<String?>)))
    .onChanged!(value);

void main() {
  group('provinces and their towns', () {
    final product = MarketProductDetail.fromJson(_withTowns());
    List<(String, double, String?, int)> towns(MarketProvince province) =>
        [for (final t in province.towns) (t.provinceCity, t.avgPrice, t.source, t.sampleSize)];

    test("a region's provinces are those with a price, or with a town that has one", () {
      expect(product.provincesIn(_r3).map((p) => (p.name, p.price?.avgPrice, p.towns.length)), [
        ('Bulacan', 120.63, 0),
        ('Nueva Ecija', null, 1),
        ('Pampanga', 99.0, 2),
      ]);
      expect(product.provincesIn(_ncr), isEmpty);
    });

    test("a town's price is OpenSTAT's where it reports the city, else its DA markets' average", () {
      final pampanga = product.provincesIn(_r3).last;
      expect(towns(pampanga), [
        ('Angeles City', 75.42, marketSourcePsa, 0),
        ('Guagua', 95.0, marketSourceDa, 2),
      ]);
      expect([pampanga.towns.last.latitude, pampanga.towns.last.longitude], [15, 121]);
    });

    test("a province is under OpenSTAT's region, or DA's when the first has no price", () {
      expect(product.provincesIn(_nir).single.towns.single.title, 'Negros Island Region - Silay City');
      expect(product.provincesIn(_westernVisayas), isEmpty);
      final withoutNir = MarketProductDetail.fromJson(_withTowns(nirRegion: false));
      expect(withoutNir.provincesIn(_westernVisayas).single.name, 'Negros Occidental');
    });

    test('the region view is unchanged: no towns among its cities and provinces', () {
      expect(product.placesIn(_r3).map((p) => p.provinceCity), ['Angeles City', 'Bulacan', 'Pampanga']);
    });

    test('a town without a centre is left off, and so is its province with nothing else', () {
      final json = _withTowns();
      json['markets'] = [_townMarket('Region III', _r3, 'Gapan Market', 70, 'Gapan City', _nuevaEcija, lat: null)];
      expect(MarketProductDetail.fromJson(json).provincesIn(_r3).map((p) => p.name), ['Bulacan', 'Pampanga']);
    });

    test('a price service without towns still offers the provinces it has prices for', () {
      final old = MarketProductDetail.fromJson(_json);
      expect(old.provincesIn(_r3).map((p) => (p.name, p.towns.length)), [('Bulacan', 0)]);
    });

    test('picking a province, then another region', () async {
      final controller = await FakeApi({'GET /market/products/4': (_) => _withTowns()}).run(() async {
        final controller = MarketProductController(productId: 4);
        await controller.load();
        return controller;
      });
      controller.selectRegion(_r3);
      controller.selectProvince('prov:3:pampanga');
      expect(controller.visibleAreas.map((a) => a.provinceCity), ['Angeles City', 'Guagua']);
      expect(controller.selectedArea?.provinceCity, 'Angeles City');
      expect(controller.mapNote, isNull);

      // OpenSTAT prices Bulacan; no town there has a DA market.
      controller.selectProvince('province:Bulacan');
      expect(controller.visibleAreas.map((a) => a.provinceCity), ['Bulacan']);
      expect(controller.mapNote, 'No town prices in Bulacan yet. Showing the province.');

      controller.selectProvince(null);
      expect(controller.visibleAreas, hasLength(3));

      // Only the region itself can be pinned here, but its towns have prices.
      controller.selectProvince('prov:3:pampanga');
      controller.selectRegion(_nir);
      expect(controller.selectedProvinceCode, isNull);
      expect(controller.visibleAreas.single.isRegion, isTrue);
      expect(controller.mapNote, 'Choose a province to see the prices in its towns.');
      controller.selectRegion(null);
      expect(controller.provinces, isEmpty);
    });
  });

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
    Future<void> open(WidgetTester tester, [Map<String, Object?>? product]) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await FakeApi({'GET /market/products/4': (_) => product ?? _json}).run(() async {
        await tester.pumpWidget(const MaterialApp(home: MarketProductPage(productId: 4, productName: 'Ampalaya')));
        await tester.pump(const Duration(milliseconds: 50));
      });
      await tester.pump(const Duration(milliseconds: 50));
    }

    testWidgets('the dashboard has no classification, and marks the region DA fills in', (tester) async {
      await open(tester);
      expect(find.textContaining('Classification', findRichText: true), findsNothing);
      expect(find.text('Retail · PSA OpenSTAT, Nov 2026'), findsOneWidget);
      // No search box: the title already names the product.
      expect(find.byIcon(Icons.search), findsNothing);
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

    testWidgets('a province narrows the map to its towns, each marked with its source', (tester) async {
      await open(tester, _withTowns());
      await FakeApi().run(() async {
        await tester.tap(find.text('Map'));
        await tester.pump(const Duration(milliseconds: 50));
      });
      expect(find.byKey(const Key('market-province')), findsNothing);
      _pick(tester, 'market-region', _r3);
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('All Provinces'), findsOneWidget);

      _pick(tester, 'market-province', 'prov:3:nueva-ecija');
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('Central Luzon - Gapan City'), findsOneWidget);
      expect(find.text('Price at one DA market here'), findsOneWidget);
      expect(find.text('Retail · DA Bantay Presyo, Dec 3, 2026'), findsOneWidget);

      _pick(tester, 'market-province', 'prov:3:pampanga');
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('City average'), findsOneWidget);
      expect(find.text('Retail · PSA OpenSTAT, Nov 2026'), findsOneWidget);

      _pick(tester, 'market-region', _ncr);
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.byKey(const Key('market-province')), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the dropdowns can be hidden for a larger map, and brought back', (tester) async {
      await open(tester, _withTowns());
      await FakeApi().run(() async {
        await tester.tap(find.text('Map'));
        await tester.pump(const Duration(milliseconds: 50));
      });
      _pick(tester, 'market-region', _r3);
      await tester.pump(const Duration(milliseconds: 50));
      _pick(tester, 'market-province', 'prov:3:pampanga');
      await tester.pump(const Duration(milliseconds: 50));

      double mapHeight() => tester.getSize(find.byType(FlutterMap)).height;
      Future<double> toggle() async {
        await tester.tap(find.byKey(const Key('market-filters-toggle')));
        await tester.pump(const Duration(milliseconds: 50));
        return mapHeight();
      }

      final before = mapHeight();
      // No pin starts out under the button.
      final button = tester.getRect(find.byKey(const Key('market-filters-toggle')));
      for (final pin in find.byIcon(Icons.location_on).evaluate()) {
        expect(tester.getRect(find.byWidget(pin.widget)).overlaps(button), isFalse);
      }
      // Both dropdowns and the gaps around them.
      expect(await toggle(), before + 102);
      expect(find.byKey(const Key('market-region')), findsNothing);
      expect(find.text('Central Luzon · Pampanga'), findsOneWidget);

      // Still hidden after a look at the dashboard, as the price card is.
      await FakeApi().run(() async {
        await tester.tap(find.text('Dashboard'));
        await tester.pump(const Duration(milliseconds: 50));
        await tester.tap(find.text('Map'));
        await tester.pump(const Duration(milliseconds: 50));
      });
      expect(find.text('Central Luzon · Pampanga'), findsOneWidget);

      expect(await toggle(), before);
      expect(find.text('Hide filters'), findsOneWidget);
      expect(find.byKey(const Key('market-province')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the map pins cities and provinces, never markets', (tester) async {
      await open(tester);
      await FakeApi().run(() async {
        await tester.tap(find.text('Map'));
        await tester.pump(const Duration(milliseconds: 50));
      });
      MarketPriceMap map() => tester.widget<MarketPriceMap>(find.byType(MarketPriceMap));
      // Opens on NCR.
      expect(map().selectedRegionName, _ncr);
      expect(map().areas.map((a) => a.provinceCity), ['Manila', 'Pasay']);
      // NCR has no provinces to pick.
      expect(find.text('Average of DA markets here'), findsOneWidget);
      expect(find.byKey(const Key('market-province')), findsNothing);

      void pickRegion(String? name) => _pick(tester, 'market-region', name);
      pickRegion(_r3);
      await tester.pump(const Duration(milliseconds: 50));
      expect(map().areas.map((a) => a.provinceCity), ['Angeles City', 'Bulacan']);
      pickRegion(null);
      await tester.pump(const Duration(milliseconds: 50));
      expect(map().areas.every((a) => a.isRegion), isTrue);
      // Never single markets, and nothing to switch to them.
      expect(find.text('Markets'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    test('a region with no city or province to pin shows itself and says why', () async {
      final controller = await FakeApi({'GET /market/products/4': (_) => _json}).run(() async {
        final controller = MarketProductController(productId: 4);
        await controller.load();
        return controller;
      });
      controller.selectRegion(_r3);
      expect(controller.visibleAreas.map((a) => a.provinceCity), ['Angeles City', 'Bulacan']);
      expect(controller.mapNote, isNull);

      // OpenSTAT has only the region here, and DA no market.
      controller.selectRegion(_nir);
      expect(controller.visibleAreas.single.isRegion, isTrue);
      expect(controller.mapNote, contains('No city or province prices'));

      controller.selectRegion(null);
      expect(controller.visibleAreas, hasLength(4));
      expect(controller.mapNote, isNull);
    });
  });
}
