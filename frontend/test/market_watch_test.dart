import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/features/market/providers/market_watch_controller.dart';
import 'package:frontend/features/market/screens/market_detail_page.dart';
import 'package:frontend/shared/data/market_service.dart';

import 'support/fake_api.dart';

Map<String, Object?> _product(int id, String name, {String? category, String classification = 'Food Products', List<String> groups = const []}) => {
      'market_product_id': id,
      'name': name,
      'classification': classification,
      'groups': groups,
      'category': category,
      'unit_measurement': 'kg',
      'source': 'da-bantay-presyo',
      'nationwide_avg': 50,
    };

/// One OpenSTAT series, as the service sends it.
Map<String, Object?> _series({String dataset = '0042M4ARN05', String type = 'retail', double price = 100, double? change}) => {
      'source': 'psa-openstat',
      'price_type': type,
      'dataset': 'psa:2M/2018NEW/$dataset',
      'national_avg': price,
      'change_pct_mom': change,
      'as_of': '2026-11-01',
    };

void main() {
  group('Market Watch sections', () {
    Future<MarketWatchController> load(List<Map<String, Object?>> products) async {
      // Inside the fake API, so the controller's client is answered by it.
      return FakeApi({'GET /market/products': (_) => products}).run(() async {
        final controller = MarketWatchController();
        await controller.load();
        return controller;
      });
    }

    test('one section per commodity group, staples first, each product listed once', () async {
      final controller = await load([
        _product(1, 'Tomato', groups: ['Vegetable', 'Fruit'], category: 'Lowland Vegetables'),
        _product(2, 'Ampalaya', category: 'Lowland Vegetables', groups: ['Vegetable']),
        _product(3, 'Rice, Well Milled', category: 'Rice', groups: ['Rice']),
        _product(4, 'Lettuce', category: 'Highland Vegetables'),
        _product(5, 'Ginger', category: 'Spices'),
        _product(6, 'Mystery'),
      ]);
      final sections = controller.grouped;
      expect(sections.map((s) => s.key), [MarketGroup.cereals, MarketGroup.fruitVegetables, MarketGroup.leafyVegetables, MarketGroup.condiments, MarketGroup.other]);
      expect(sections[1].value.map((p) => p.name), ['Ampalaya', 'Tomato']);
      expect(sections.expand((s) => s.value).length, 6);
      expect(controller.groups, sections.map((s) => s.key));
    });

    test("OpenSTAT's table number decides the group before any label", () async {
      // Cabbage is Highland Vegetables to DA; OpenSTAT's table 05 is Fruit
      // Vegetables, 04 Condiments.
      final controller = await load([
        _product(1, 'Squash', category: 'Highland Vegetables')..['series'] = [_series(dataset: '0042M4ARN05')],
        _product(2, 'Pepper', category: 'Lowland Vegetables')..['series'] = [_series(dataset: '0032M4AFN04', type: 'farmgate')],
      ]);
      expect(controller.grouped.map((s) => s.key), [MarketGroup.fruitVegetables, MarketGroup.condiments]);
    });

    test('a group chip narrows to that group and shows all of it', () async {
      final controller = await load([
        _product(1, 'Ampalaya', category: 'Lowland Vegetables'),
        _product(2, 'Ginger', category: 'Spices'),
      ]);
      expect(controller.isExpanded(MarketGroup.condiments), isFalse);
      controller.setGroup(MarketGroup.condiments);
      expect(controller.grouped.single.value.single.name, 'Ginger');
      expect(controller.isExpanded(MarketGroup.condiments), isTrue);
      controller.setGroup(null);
      expect(controller.grouped, hasLength(2));
    });

    test('the search box matches a group and a category too', () async {
      final controller = await load([
        _product(1, 'Ampalaya', category: 'Lowland Vegetables'),
        _product(2, 'Ginger', category: 'Spices'),
      ]);
      controller.setQuery('condiment');
      expect(controller.grouped.single.value.single.name, 'Ginger');
      controller.setQuery('lowland');
      expect(controller.grouped.single.value.single.name, 'Ampalaya');
    });
  });

  group('which price is shown', () {
    MarketProductSummary parse(List<Map<String, Object?>> series, {Object? daPrice = 50}) =>
        MarketProductSummary.fromJson(_product(1, 'Ampalaya')..['series'] = series..['nationwide_avg'] = daPrice..['change_pct'] = 1);

    test("OpenSTAT's retail price comes before DA's", () {
      final product = parse([_series(type: 'wholesale', price: 70), _series(price: 111.14, change: -3.5)]);
      expect([product.nationwideAvg, product.changePct, product.priceTypeLabel, product.isMonthly], [111.14, -3.5, 'Retail', true]);
      expect(product.asOf, DateTime(2026, 11));
    });

    test("DA's retail price comes before OpenSTAT's wholesale or farmgate", () {
      final product = parse([_series(type: 'farmgate', price: 30)]);
      expect([product.nationwideAvg, product.source, product.priceTypeLabel], [50, marketSourceDa, 'Retail']);
    });

    test('a crop nobody prices at retail shows what OpenSTAT has', () {
      final product = parse([_series(type: 'farmgate', price: 30)], daPrice: null);
      expect([product.nationwideAvg, product.source, product.priceTypeLabel], [30, marketSourcePsa, 'Farmgate']);
    });
  });

  group('the price a listing is compared with', () {
    Map<String, Object?> answer(Map<String, Object?> more) =>
        {'market_product_id': 1, 'name': 'Ampalaya', 'unit_measurement': 'kg', 'region': 'Region III', 'region_avg': 104.95, 'nationwide_avg': 95.66, ...more};

    test('is the closest place the server found', () {
      final reference = MarketReference.fromJson(answer({'price': 75.42, 'area_level': 'city', 'area_name': 'Angeles City'}));
      expect([reference.comparisonPrice, reference.scopeLabel], [75.42, 'in Angeles City']);
      final national = MarketReference.fromJson(answer({'price': 111.14, 'area_level': 'national', 'area_name': 'Philippines'}));
      expect([national.comparisonPrice, national.scopeLabel], [111.14, 'nationwide']);
    });

    test('is the region from a server that only knows regions', () {
      final reference = MarketReference.fromJson(answer({}));
      expect([reference.comparisonPrice, reference.scopeLabel], [104.95, 'in Region III']);
    });

    test("is asked for with the seller's city, province and region", () async {
      final api = FakeApi({'GET /market/reference': (_) => answer({})});
      await api.run(() => MarketService().fetchReference(crop: 'Ampalaya', region: 'Region III', province: 'Pampanga', city: ' '));
      expect(api.requests.single.url.queryParameters, {'crop': 'Ampalaya', 'region': 'Region III', 'province': 'Pampanga', 'scope': 'all'});
    });
  });

  group('the new fields', () {
    test('a response from before the service added them still parses, as nulls', () {
      MarketProductSummary parse(String name, List<String> groups) =>
          MarketProductSummary.fromJson(_product(1, name, groups: groups)..remove('category'));
      final summary = parse('Tomato', ['Vegetable', 'Fruit']);
      expect(summary.category, isNull);
      expect(summary.group, MarketGroup.fruitVegetables);
      expect(parse('Mango (carabao)', ['Fruit']).group, MarketGroup.fruits);
      expect(parse('Cabbage', ['Vegetable', 'Leafy']).group, MarketGroup.leafyVegetables);

      final market = MarketAreaPrice.fromJson({'region': 'NCR', 'area_type': 'market', 'province_city': 'Quinta Market', 'avg_price': 80});
      expect(market.areaCode, '');
      expect([market.city, market.province, market.locationBasis], [null, null, null]);
    });

    test('a market detail reads every field the service sends', () {
      final detail = MarketDetail.fromJson({
        'area_code': 'mkt:030000000:abucay-public-market',
        'name': 'Abucay Public Market',
        'region': 'Region III',
        'region_name': 'Central Luzon',
        'region_code': '030000000',
        'city': 'Abucay',
        'province': 'Bataan',
        'location_basis': 'name',
        'latitude': null,
        'longitude': null,
        'source': 'da-bantay-presyo',
        'as_of': '2026-12-03',
        'commodity_count': 2,
        'commodities': [
          {'market_product_id': 82, 'name': 'Rice, Imported Premium', 'category': 'Rice', 'unit_measurement': 'kg', 'price': 55, 'region_avg': 55.41, 'vs_region_pct': -0.74, 'change_pct': null},
          {'market_product_id': 9, 'name': 'Mystery Root', 'unit_measurement': 'kg', 'price': 30},
        ],
      });
      expect(detail.location, 'Abucay, Bataan');
      expect(detail.isLocationApproximate, isFalse);
      expect(detail.attributionText, daAttributionText);
      expect(detail.commodities.first.vsRegionPct, -0.74);
      expect(groupCommoditiesByCategory(detail.commodities).map((s) => s.key), ['Rice', 'Other']);
    });
  });

  group('the market page', () {
    Future<void> open(WidgetTester tester, Object? answer) async {
      const code = 'mkt:130000000:gone-market';
      await FakeApi({'GET /market/markets/${Uri.encodeComponent(code)}': (_) => answer}).run(() async {
        await tester.pumpWidget(const MaterialApp(home: MarketDetailPage(code: code, marketName: 'Gone Market')));
        await tester.pump(const Duration(milliseconds: 50));
      });
      await tester.pumpAndSettle();
    }

    testWidgets('a market DA stopped listing says so', (tester) async {
      await open(tester, {'area_code': 'mkt:130000000:gone-market', 'name': 'Gone Market', 'region_name': 'National Capital Region', 'as_of': null, 'commodities': []});
      expect(find.text('DA no longer lists prices for this market.'), findsOneWidget);
      expect(find.text('Location unknown · National Capital Region'), findsOneWidget);
      expect(find.text('No current prices'), findsOneWidget);
    });

    testWidgets('an unknown market shows the error with a retry', (tester) async {
      await open(tester, FakeApi.refused(404, 'Market not found'));
      expect(find.text('Market not found'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);
    });

    testWidgets('a failed refresh says so and keeps the prices; the next good one clears it', (tester) async {
      const code = 'mkt:130000000:paco-market';
      Object? answer = {
        'area_code': code,
        'name': 'Paco Market',
        'region_name': 'National Capital Region',
        'as_of': '2026-12-03',
        'commodities': [
          {'market_product_id': 4, 'name': 'Ampalaya', 'category': 'Lowland Vegetables', 'unit_measurement': 'kg', 'price': 80},
        ],
      };
      final good = answer;
      final api = FakeApi({'GET /market/markets/${Uri.encodeComponent(code)}': (_) => answer});
      Future<void> pullToRefresh() async {
        // What a pull down does: the indicator runs the page's onRefresh.
        await api.run(() async {
          final refreshed = tester.state<RefreshIndicatorState>(find.byType(RefreshIndicator)).show();
          await tester.pumpAndSettle();
          await refreshed;
        });
        await tester.pumpAndSettle();
      }

      await api.run(() async {
        await tester.pumpWidget(const MaterialApp(home: MarketDetailPage(code: code, marketName: 'Paco Market')));
        await tester.pump(const Duration(milliseconds: 50));
      });
      await tester.pumpAndSettle();
      expect(find.text('Ampalaya'), findsOneWidget);

      answer = FakeApi.refused(503, 'Market prices are loading. Please try again in a minute.');
      await pullToRefresh();
      expect(api.requests, hasLength(2));
      expect(find.text("Couldn't refresh: Market prices are loading. Please try again in a minute."), findsOneWidget);
      expect(find.text('Ampalaya'), findsOneWidget);

      answer = good;
      await pullToRefresh();
      expect(api.requests, hasLength(3));
      expect(find.textContaining("Couldn't refresh"), findsNothing);
      expect(find.text('Ampalaya'), findsOneWidget);
    });
  });
}
