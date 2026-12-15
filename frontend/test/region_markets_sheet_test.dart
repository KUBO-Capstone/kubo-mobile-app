import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/features/market/screens/market_product_page.dart';
import 'package:frontend/features/market/widgets/region_markets_sheet.dart';
import 'package:frontend/shared/data/market_service.dart';

import 'support/fake_api.dart';

Map<String, Object?> _region(String region, String name, int markets) => {
      'region': region,
      'region_name': name,
      'area_type': 'region',
      'province_city': '',
      'avg_price': 90,
      'lowest_price': 80,
      'highest_price': 100,
      'sample_size': markets,
      'unit_measurement': 'kg',
      'as_of': '2026-12-10',
      'source': 'da-bantay-presyo',
      'change_pct': null,
    };

Map<String, Object?> _market(String region, String name, String market, double price, {String? city, String? province, String? code}) => {
      'region': region,
      'region_name': name,
      'area_type': 'market',
      'area_code': code,
      'province_city': market,
      'city': city,
      'province': province,
      'avg_price': price,
      'lowest_price': price,
      'highest_price': price,
      'sample_size': 1,
      'unit_measurement': 'kg',
      'as_of': '2026-12-10',
      'source': 'da-bantay-presyo',
      'change_pct': null,
    };

const _ncr = 'National Capital Region';
const _r3 = 'Central Luzon';
const _quinta = 'mkt:130000000:quinta-market';

final _product = {
  'market_product_id': 4,
  'name': 'Ampalaya',
  'classification': 'Food Products',
  'groups': ['Lowland Vegetables'],
  'unit_measurement': 'kg',
  'dti_srp': null,
  'as_of': '2026-12-10',
  'source': 'da-bantay-presyo',
  'nationwide_avg': 95.56,
  'change_pct': null,
  'highest_price': 200,
  'lowest_price': 40,
  'areas': [_region('NCR', _ncr, 4), _region('Region III', _r3, 2), _region('Region V', 'Bicol', 11)],
  'markets': [
    _market('NCR', _ncr, 'Pasay City Market', 95, city: 'Pasay', province: 'Metro Manila'),
    _market('NCR', _ncr, 'Quinta Market', 80, city: 'Manila', province: 'Metro Manila', code: _quinta),
    _market('NCR', _ncr, 'Mystery Market', 120),
    _market('NCR', _ncr, 'Paco Market', 85.5, city: 'Manila', province: 'Metro Manila'),
    _market('Region III', _r3, 'Tarlac Public Market', 104),
    _market('Region III', _r3, 'Angeles City Market', 110),
  ],
};

void main() {
  Future<void> openPage(WidgetTester tester, {FakeApi? api}) async {
    await (api ?? FakeApi({'GET /market/products/4': (_) => _product})).run(() async {
      await tester.pumpWidget(const MaterialApp(home: MarketProductPage(productId: 4, productName: 'Ampalaya')));
      await tester.pump(const Duration(milliseconds: 50));
    });
    await tester.pumpAndSettle();
  }

  double top(WidgetTester tester, String text) => tester.getTopLeft(find.text(text)).dy;

  testWidgets("tapping NCR's market count lists its markets by city, unplaced ones last", (tester) async {
    await openPage(tester);
    await tester.tap(find.text('4 markets'));
    await tester.pumpAndSettle();

    expect(find.text('Markets in National Capital Region'), findsOneWidget);
    expect(find.text('Ampalaya · 4 markets · DA Bantay Presyo, Dec 10, 2026'), findsOneWidget);
    expect(top(tester, 'Manila'), lessThan(top(tester, 'Pasay')));
    expect(top(tester, 'Pasay'), lessThan(top(tester, 'Location unknown')));
    expect(find.text('Metro Manila'), findsNWidgets(2));
    // A–Z within a city, each with its price.
    expect(top(tester, 'Paco Market'), lessThan(top(tester, 'Quinta Market')));
    expect(top(tester, 'Manila'), lessThan(top(tester, 'Paco Market')));
    expect(top(tester, 'Location unknown'), lessThan(top(tester, 'Mystery Market')));
    expect(find.text('₱85.50 / kg'), findsOneWidget);
    expect(find.text('₱80 / kg'), findsOneWidget);
    // Only this region's markets.
    expect(find.text('Tarlac Public Market'), findsNothing);
  });

  testWidgets('a region without cities is one A–Z list without headings', (tester) async {
    await openPage(tester);
    await tester.tap(find.text('2 markets'));
    await tester.pumpAndSettle();

    expect(find.text('Markets in Central Luzon'), findsOneWidget);
    expect(top(tester, 'Angeles City Market'), lessThan(top(tester, 'Tarlac Public Market')));
    expect(find.text('Location unknown'), findsNothing);
  });

  testWidgets('a region whose markets are not listed says so', (tester) async {
    await openPage(tester);
    await tester.tap(find.text('11 markets'));
    await tester.pumpAndSettle();

    expect(find.text('DA lists no individual markets for this region yet.'), findsOneWidget);
  });

  testWidgets("tapping a market opens its page, asking for it by its encoded code", (tester) async {
    final api = FakeApi({
      'GET /market/products/4': (_) => _product,
      'GET /market/markets/${Uri.encodeComponent(_quinta)}': (_) => {
            'area_code': _quinta,
            'name': 'Quinta Market',
            'region': 'NCR',
            'region_name': _ncr,
            'city': 'Manila',
            'province': 'Metro Manila',
            'location_basis': 'inferred',
            'as_of': '2026-12-03',
            'commodity_count': 1,
            'attribution': {'text': 'Source: Department of Agriculture, Bantay Presyo'},
            'commodities': [
              {'market_product_id': 4, 'name': 'Ampalaya', 'category': 'Lowland Vegetables', 'unit_measurement': 'kg', 'price': 80, 'region_avg': 90, 'vs_region_pct': -11.11},
            ],
          },
    });
    await openPage(tester, api: api);
    await tester.tap(find.text('4 markets'));
    await tester.pumpAndSettle();
    // Only a market with a code has a page to open.
    expect(find.byIcon(Icons.chevron_right), findsOneWidget);

    await api.run(() async {
      await tester.tap(find.text('Quinta Market'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
    });
    await tester.pumpAndSettle();

    expect(api.requests.last.url.path, '/api/market/markets/mkt%3A130000000%3Aquinta-market');
    expect(find.text('Manila, Metro Manila · National Capital Region'), findsOneWidget);
    expect(find.text('Approximate location'), findsOneWidget);
    expect(find.text('Lowland Vegetables'), findsOneWidget);
    // Region average, then how far this market is from it.
    expect(find.text('₱90'), findsOneWidget);
    expect(find.text('-11.1%'), findsOneWidget);
  });

  test('a blank city counts as unknown', () {
    final market = MarketAreaPrice.fromJson(_market('NCR', _ncr, 'X Market', 1, city: '  '));
    expect(market.city, isNull);
    expect(groupMarketsByCity([market]).single.city, isNull);
  });
}
