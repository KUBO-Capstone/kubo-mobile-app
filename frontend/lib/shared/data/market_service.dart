import 'package:http/http.dart' as http;

import '../../core/constants/api_config.dart';
import '../../l10n/l10n.dart';
import 'api_request.dart';
import 'ph_addresses.dart';

/// Where a price comes from, as the server names it.
const String marketSourceDa = 'da-bantay-presyo';
const String marketSourcePsa = 'psa-openstat';

/// Whether [source] is one of the two above.
bool isMarketData(String? source) => source == marketSourcePsa || source == marketSourceDa;

/// Human label for a price's source.
String marketSourceLabel(String? source) => switch (source) {
      marketSourcePsa => 'PSA OpenSTAT',
      marketSourceDa => 'DA Bantay Presyo',
      _ => 'Unknown',
    };

/// "Source: Department of Agriculture, Bantay Presyo" when the server sends
/// no attribution text of its own.
const String daAttributionText = 'Source: Department of Agriculture, Bantay Presyo';

/// What the commodities are divided into: PSA OpenSTAT's own commodity
/// groups, so every product is in exactly one. In the order the tab shows
/// them, staples first.
enum MarketGroup {
  cereals('Rice & Corn'),
  fruitVegetables('Fruit Vegetables'),
  leafyVegetables('Leafy Vegetables'),
  rootCrops('Root Crops'),
  legumes('Beans & Legumes'),
  condiments('Spices & Condiments'),
  fruits('Fruits'),
  commercialCrops('Commercial Crops'),
  other('Other');

  const MarketGroup(this.label);

  final String label;
}

/// OpenSTAT numbers its price tables by group, the same way for retail,
/// wholesale and farmgate: `.../0042M4ARN05` is Fruit Vegetables.
const _groupsByTable = <MarketGroup>[
  MarketGroup.cereals,
  MarketGroup.rootCrops,
  MarketGroup.legumes,
  MarketGroup.condiments,
  MarketGroup.fruitVegetables,
  MarketGroup.leafyVegetables,
  MarketGroup.fruits,
  MarketGroup.commercialCrops,
];

/// For products OpenSTAT does not cover: DA's categories, and the groups of
/// Kubo's own tables.
const _groupsByName = <String, MarketGroup>{
  'rice': MarketGroup.cereals,
  'corn': MarketGroup.cereals,
  'grain': MarketGroup.cereals,
  'legumes': MarketGroup.legumes,
  'legume': MarketGroup.legumes,
  'spices': MarketGroup.condiments,
  'bulb': MarketGroup.condiments,
  'root': MarketGroup.rootCrops,
  'leafy': MarketGroup.leafyVegetables,
  // What DA prices here that OpenSTAT does not: lettuces and cabbages.
  'highland vegetables': MarketGroup.leafyVegetables,
  'lowland vegetables': MarketGroup.fruitVegetables,
  'fiber': MarketGroup.commercialCrops,
  'oilseed': MarketGroup.commercialCrops,
  'sugar crop': MarketGroup.commercialCrops,
  'industrial': MarketGroup.commercialCrops,
  'fruits': MarketGroup.fruits,
  // Before the loose "Fruit" tag: Tomato is tagged with both.
  'vegetable': MarketGroup.fruitVegetables,
  'fruit': MarketGroup.fruits,
};

MarketGroup _groupOf({required String name, required List<Map<String, dynamic>> series, String? category, List<String> groups = const []}) {
  for (final entry in series) {
    final table = RegExp(r'0([1-8])$').firstMatch(entry['dataset']?.toString() ?? '');
    if (table != null) return _groupsByTable[int.parse(table.group(1)!) - 1];
  }
  // OpenSTAT files peppers under condiments; DA's red one is not in it.
  if (name.toLowerCase().contains('pepper')) return MarketGroup.condiments;
  final names = [if (category != null) category, ...groups].map((g) => g.toLowerCase()).toSet();
  for (final known in _groupsByName.entries) {
    if (names.contains(known.key)) return known.value;
  }
  return MarketGroup.other;
}

List<Map<String, dynamic>> _objects(Object? list) =>
    (list as List<dynamic>? ?? const []).whereType<Map<String, dynamic>>().toList(growable: false);

/// The OpenSTAT series a product is priced by, or null when DA's price is
/// used. Retail is the price a shopper pays, so OpenSTAT's retail comes
/// first, then DA's (also retail), and wholesale or farmgate only for a crop
/// nobody prices at retail (copra, palay).
Map<String, dynamic>? _pricingSeries(Map<String, dynamic> json) {
  final priced = _objects(json['series']).where((s) => s['national_avg'] is num).toList(growable: false);
  for (final series in priced) {
    if (series['price_type'] == 'retail') return series;
  }
  if (json['nationwide_avg'] is num) return null;
  return priced.firstOrNull;
}

/// One line of the Market tab table (`GET /api/market/products`).
///
/// [nationwideAvg], [changePct], [asOf], [source] and [priceType] all
/// describe one price: OpenSTAT's monthly one where it has it, else DA's
/// daily one (see [_pricingSeries]).
class MarketProductSummary {
  const MarketProductSummary({
    required this.id,
    required this.name,
    required this.groups,
    required this.unit,
    this.group = MarketGroup.other,
    this.category,
    this.priceType = 'retail',
    this.dtiSrp,
    this.asOf,
    this.source,
    this.nationwideAvg,
    this.changePct,
  });

  factory MarketProductSummary.fromJson(Map<String, dynamic> json) {
    final series = _pricingSeries(json);
    final name = json['name']?.toString() ?? '';
    final groups = (json['groups'] as List<dynamic>? ?? const []).map((g) => g.toString()).toList(growable: false);
    final category = _nonEmpty(json['category']);
    return MarketProductSummary(
      id: (json['market_product_id'] as num).toInt(),
      name: name,
      groups: groups,
      group: _groupOf(name: name, series: _objects(json['series']), category: category, groups: groups),
      unit: json['unit_measurement']?.toString() ?? 'kg',
      category: category,
      dtiSrp: (json['dti_srp'] as num?)?.toDouble(),
      priceType: series?['price_type']?.toString() ?? 'retail',
      asOf: DateTime.tryParse((series ?? json)['as_of']?.toString() ?? ''),
      source: (series ?? json)['source']?.toString(),
      nationwideAvg: ((series == null ? json['nationwide_avg'] : series['national_avg']) as num?)?.toDouble(),
      changePct: ((series == null ? json['change_pct'] : series['change_pct_mom']) as num?)?.toDouble(),
    );
  }

  final int id;
  final String name;

  /// The section and filter the product is under.
  final MarketGroup group;

  /// The server's looser tags, for the search box (Tomato: Vegetable, Fruit).
  final List<String> groups;

  /// DA's category (Rice, Lowland Vegetables...), also searched.
  final String? category;
  final String unit;

  /// `retail`, `wholesale` or `farmgate`.
  final String priceType;
  final double? dtiSrp;

  /// Newest recorded date; the first of the month for a monthly price.
  final DateTime? asOf;

  /// Where the figures come from; see [marketSourceLabel].
  final String? source;
  final double? nationwideAvg;

  /// In percent: vs a month earlier for OpenSTAT, a week for DA.
  final double? changePct;

  bool get isMonthly => source == marketSourcePsa;

  /// "Retail", "Wholesale", "Farmgate".
  String get priceTypeLabel => priceType.isEmpty ? '' : tr('${priceType[0].toUpperCase()}${priceType.substring(1)}');
}

String? _nonEmpty(Object? value) {
  final text = value?.toString().trim() ?? '';
  return text.isEmpty ? null : text;
}

/// How large a place a [MarketAreaPrice] covers.
enum MarketAreaLevel { region, province, city, market }

/// The OpenSTAT province a market or city lies in. Its region can differ from
/// the one DA lists the market under: DA still has Negros Occidental in
/// Western Visayas, OpenSTAT in the Negros Island Region.
class MarketProvinceRef {
  const MarketProvinceRef({required this.code, required this.name, required this.regionCode});

  static MarketProvinceRef? fromJson(Object? json) {
    if (json is! Map<String, dynamic>) return null;
    final code = _nonEmpty(json['code']);
    final name = _nonEmpty(json['name']);
    if (code == null || name == null) return null;
    return MarketProvinceRef(code: code, name: name, regionCode: json['region_code']?.toString() ?? '');
  }

  final String code;
  final String name;
  final String regionCode;
}

/// A province to pick on the map: its own price, and its towns'.
class MarketProvince {
  const MarketProvince({required this.code, required this.name, required this.regionName, required this.towns, this.price});

  final String code;
  final String name;
  final String regionName;

  /// OpenSTAT's price for the province; null where it has none.
  final MarketAreaPrice? price;

  /// Its cities and municipalities with a price, A to Z: OpenSTAT's for the
  /// few cities it reports, the average of DA's markets in the town
  /// otherwise (most towns have one). All have coordinates.
  final List<MarketAreaPrice> towns;
}

/// A price somewhere: a region's (a dashboard row), a province's, city's or
/// single market's (a map pin).
class MarketAreaPrice {
  const MarketAreaPrice({
    required this.region,
    required this.regionName,
    required this.provinceCity,
    required this.avgPrice,
    required this.lowestPrice,
    required this.highestPrice,
    required this.unit,
    this.level = MarketAreaLevel.market,
    this.sampleSize = 1,
    this.areaCode = '',
    this.city,
    this.province,
    this.provinceRef,
    this.cityLatitude,
    this.cityLongitude,
    this.locationBasis,
    this.latitude,
    this.longitude,
    this.asOf,
    this.source,
    this.changePct,
  });

  /// A DA figure: a region's aggregate or one market.
  factory MarketAreaPrice.fromJson(Map<String, dynamic> json) {
    return MarketAreaPrice(
      region: json['region']?.toString() ?? '',
      regionName: json['region_name']?.toString() ?? '',
      level: json['area_type'] == 'region' ? MarketAreaLevel.region : MarketAreaLevel.market,
      provinceCity: json['province_city']?.toString() ?? '',
      areaCode: json['area_code']?.toString() ?? '',
      city: _nonEmpty(json['city']),
      province: _nonEmpty(json['province']),
      provinceRef: MarketProvinceRef.fromJson(json['province_area']),
      cityLatitude: (json['city_latitude'] as num?)?.toDouble(),
      cityLongitude: (json['city_longitude'] as num?)?.toDouble(),
      locationBasis: _nonEmpty(json['location_basis']),
      avgPrice: (json['avg_price'] as num?)?.toDouble() ?? 0,
      lowestPrice: (json['lowest_price'] as num?)?.toDouble() ?? 0,
      highestPrice: (json['highest_price'] as num?)?.toDouble() ?? 0,
      sampleSize: (json['sample_size'] as num?)?.toInt() ?? 1,
      unit: json['unit_measurement']?.toString() ?? 'kg',
      latitude: (json['latitude'] as num?)?.toDouble(),
      longitude: (json['longitude'] as num?)?.toDouble(),
      asOf: DateTime.tryParse(json['as_of']?.toString() ?? ''),
      source: json['source']?.toString(),
      changePct: (json['change_pct'] as num?)?.toDouble(),
    );
  }

  /// An OpenSTAT figure (`series_areas[].areas[]`): one average per area.
  /// [marketCount] is how many DA markets the area has. Null for the national
  /// figure.
  static MarketAreaPrice? fromSeriesArea(Map<String, dynamic> json, {required String unit, int marketCount = 0}) {
    final level = switch (json['area_level']) {
      'region' => MarketAreaLevel.region,
      'province' => MarketAreaLevel.province,
      'city' => MarketAreaLevel.city,
      _ => null,
    };
    final price = (json['avg_price'] as num?)?.toDouble();
    if (level == null || price == null) return null;
    final name = json['area_name']?.toString() ?? '';
    return MarketAreaPrice(
      region: json['region']?.toString() ?? '',
      regionName: json['region_name']?.toString() ?? '',
      level: level,
      provinceCity: level == MarketAreaLevel.region ? '' : name,
      city: level == MarketAreaLevel.city ? name : null,
      province: level == MarketAreaLevel.province ? name : null,
      provinceRef: MarketProvinceRef.fromJson(json['province_area']),
      areaCode: json['area_code']?.toString() ?? '',
      avgPrice: price,
      lowestPrice: price,
      highestPrice: price,
      sampleSize: marketCount,
      unit: unit,
      latitude: (json['latitude'] as num?)?.toDouble(),
      longitude: (json['longitude'] as num?)?.toDouble(),
      asOf: DateTime.tryParse(json['as_of']?.toString() ?? ''),
      source: marketSourcePsa,
      changePct: (json['change_pct_mom'] as num?)?.toDouble(),
    );
  }

  final String region;
  final String regionName;
  final MarketAreaLevel level;

  /// The market, city or province; empty for a region.
  final String provinceCity;
  final double avgPrice;
  final double lowestPrice;
  final double highestPrice;

  /// DA markets in the area; 1 for a market.
  final int sampleSize;

  /// The service's code for this area: a market's opens its page
  /// (`mkt:130000000:quinta-market`). Empty from Kubo's own tables.
  final String areaCode;

  /// Where a market is, when known: DA lists markets by name only, so these
  /// come from a hand-kept list. Null for region rows and unplaced markets.
  final String? city;
  final String? province;

  /// Null in NCR, and for markets whose city is unknown.
  final MarketProvinceRef? provinceRef;

  /// The centre of a market's [city], outside NCR. Not where the market is.
  final double? cityLatitude;
  final double? cityLongitude;

  /// How the city was decided: name, inferred (placed by hand, unchecked),
  /// verified, or null.
  final String? locationBasis;
  final String unit;
  final double? latitude;
  final double? longitude;
  final DateTime? asOf;
  final String? source;
  final double? changePct;

  bool get isRegion => level == MarketAreaLevel.region;
  bool get isMonthly => source == marketSourcePsa;
  bool get hasCoordinates => latitude != null && longitude != null;

  /// "National Capital Region" for a region, "National Capital Region -
  /// Commonwealth Market" for a place in it.
  String get title => isRegion || provinceCity.isEmpty ? regionName : '$regionName - $provinceCity';
}

/// DA's regions in DA's order, then the one only OpenSTAT has.
const _regionOrder = <String>[
  'Region I', 'Region II', 'Region III', 'Region IV-A', 'Region IV-B', 'Region V', 'Region VI', 'Region VII', 'Region VIII',
  'Region IX', 'Region X', 'Region XI', 'Region XII', 'Region XIII', 'NCR', 'CAR', 'BARMM', 'NIR',
];

int _regionRank(String region) {
  final rank = _regionOrder.indexOf(region);
  return rank < 0 ? _regionOrder.length : rank;
}

/// DA's average for each city of [markets] (one region's). Unplaced markets
/// are left out. The pin goes in the middle of the city's markets, when any
/// is on the map; [atCityCentre] puts it at the centre of the city instead.
/// [regionName] replaces the region DA lists the markets under.
List<MarketAreaPrice> _cityAverages(Iterable<MarketAreaPrice> markets, {String? regionName, bool atCityCentre = false}) {
  final byCity = <(String, String), List<MarketAreaPrice>>{};
  for (final market in markets) {
    final city = market.city;
    if (city != null) byCity.putIfAbsent((city, market.province ?? ''), () => []).add(market);
  }
  double mean(Iterable<double> values) => values.reduce((a, b) => a + b) / values.length;
  return [
    for (final group in byCity.values)
      () {
        final prices = group.map((m) => m.avgPrice);
        final placed = group.where((m) => m.hasCoordinates);
        final first = group.first;
        return MarketAreaPrice(
          region: first.region,
          regionName: regionName ?? first.regionName,
          level: MarketAreaLevel.city,
          provinceCity: first.city!,
          city: first.city,
          province: first.province,
          avgPrice: (mean(prices) * 100).round() / 100,
          lowestPrice: prices.reduce((a, b) => a < b ? a : b),
          highestPrice: prices.reduce((a, b) => a > b ? a : b),
          sampleSize: group.length,
          unit: first.unit,
          latitude: atCityCentre ? first.cityLatitude : (placed.isEmpty ? null : mean(placed.map((m) => m.latitude!))),
          longitude: atCityCentre ? first.cityLongitude : (placed.isEmpty ? null : mean(placed.map((m) => m.longitude!))),
          asOf: first.asOf,
          source: first.source,
        );
      }(),
  ];
}

/// The provinces with something to show on the map, A to Z. [published] are
/// OpenSTAT's provinces and cities, [markets] DA's, [regions] the product's
/// region rows.
List<MarketProvince> _provincesOf(Iterable<MarketAreaPrice> published, Iterable<MarketAreaPrice> markets, Iterable<MarketAreaPrice> regions) {
  final refs = <String, MarketProvinceRef>{};
  final prices = <String, MarketAreaPrice>{for (final p in published) if (p.level == MarketAreaLevel.province) p.areaCode: p};
  final cities = <String, List<MarketAreaPrice>>{};
  final marketsIn = <String, List<MarketAreaPrice>>{};
  for (final (places, byProvince) in [(published, cities), (markets, marketsIn)]) {
    for (final place in places) {
      final ref = place.provinceRef;
      if (ref == null) continue;
      refs[ref.code] = ref;
      byProvince.putIfAbsent(ref.code, () => []).add(place);
    }
  }
  final regionNames = {for (final region in regions) region.areaCode: region.regionName};

  final provinces = <MarketProvince>[];
  for (final code in {...prices.keys, ...refs.keys}) {
    final price = prices[code];
    final ref = refs[code];
    final own = cities[code] ?? const <MarketAreaPrice>[];
    final daMarkets = marketsIn[code] ?? const <MarketAreaPrice>[];
    // A product without a price for the province's region keeps it under the
    // region its markets are listed in.
    final regionName = price?.regionName ?? regionNames[ref!.regionCode] ?? (daMarkets.firstOrNull ?? own.first).regionName;
    final reported = own.map((c) => PhAddresses.comparable(c.provinceCity)).toSet();
    final towns = [
      ...own,
      for (final town in _cityAverages(daMarkets, regionName: regionName, atCityCentre: true))
        if (!reported.contains(PhAddresses.comparable(town.provinceCity))) town,
    ].where((t) => t.hasCoordinates).toList()
      ..sort((a, b) => a.provinceCity.toLowerCase().compareTo(b.provinceCity.toLowerCase()));
    if (price == null && towns.isEmpty) continue;
    provinces.add(MarketProvince(code: code, name: price?.provinceCity ?? ref!.name, regionName: regionName, price: price, towns: towns));
  }
  return provinces..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
}

/// Product dashboard (`GET /api/market/products/:id`).
///
/// Region, province and city prices are OpenSTAT's; single markets are DA's.
/// Where OpenSTAT has no figure, DA's average fills in and says so in its
/// [MarketAreaPrice.source]: a region OpenSTAT skips, and the cities of NCR,
/// which OpenSTAT reports as one figure. Towns ([provinces]) are DA's, but for
/// the few cities OpenSTAT reports.
class MarketProductDetail extends MarketProductSummary {
  const MarketProductDetail({
    required super.id,
    required super.name,
    required super.groups,
    required super.unit,
    required this.areas,
    required this.markets,
    this.places = const [],
    this.provinces = const [],
    super.group,
    super.category,
    super.priceType,
    super.dtiSrp,
    super.asOf,
    super.source,
    super.nationwideAvg,
    super.changePct,
    this.highestPrice,
    this.lowestPrice,
  });

  factory MarketProductDetail.fromJson(Map<String, dynamic> json) {
    final summary = MarketProductSummary.fromJson(json);
    final daRegions = _objects(json['areas']).map(MarketAreaPrice.fromJson).toList(growable: false);
    final markets = _objects(json['markets']).map(MarketAreaPrice.fromJson).toList(growable: false);

    final published = <MarketAreaPrice>[];
    if (summary.isMonthly) {
      final marketCounts = {for (final region in daRegions) region.region: region.sampleSize};
      final series = _objects(json['series_areas']).where((s) => s['price_type'] == summary.priceType).firstOrNull;
      for (final area in _objects(series?['areas'])) {
        final isRegion = area['area_level'] == 'region';
        final price = MarketAreaPrice.fromSeriesArea(area, unit: summary.unit, marketCount: isRegion ? marketCounts[area['region']] ?? 0 : 0);
        if (price != null) published.add(price);
      }
    }

    final publishedRegions = published.where((a) => a.isRegion).toList(growable: false);
    final covered = publishedRegions.map((a) => a.region).toSet();
    final areas = [...publishedRegions, ...daRegions.where((a) => !covered.contains(a.region))];
    // Stable: regions not in the list keep the server's order, at the end.
    final order = {for (final (i, area) in areas.indexed) area: i};
    areas.sort((a, b) {
      final byRank = _regionRank(a.region).compareTo(_regionRank(b.region));
      return byRank != 0 ? byRank : order[a]!.compareTo(order[b]!);
    });

    final places = published.where((a) => !a.isRegion).toList();
    final brokenDown = places.map((a) => a.region).toSet();
    for (final region in markets.map((m) => m.region).toSet().difference(brokenDown)) {
      places.addAll(_cityAverages(markets.where((m) => m.region == region)));
    }
    places.sort((a, b) => a.provinceCity.toLowerCase().compareTo(b.provinceCity.toLowerCase()));

    double? extreme(String field, double Function(double, double) pick) =>
        publishedRegions.isEmpty ? (json[field] as num?)?.toDouble() : publishedRegions.map((a) => a.avgPrice).reduce(pick);
    return MarketProductDetail(
      id: summary.id,
      name: summary.name,
      groups: summary.groups,
      group: summary.group,
      unit: summary.unit,
      category: summary.category,
      priceType: summary.priceType,
      dtiSrp: summary.dtiSrp,
      asOf: summary.asOf,
      source: summary.source,
      nationwideAvg: summary.nationwideAvg,
      changePct: summary.changePct,
      highestPrice: extreme('highest_price', (a, b) => a > b ? a : b),
      lowestPrice: extreme('lowest_price', (a, b) => a < b ? a : b),
      areas: areas,
      places: places,
      provinces: _provincesOf(published, markets, areas),
      markets: markets,
    );
  }

  /// Across the regions: of their averages for OpenSTAT, of every market for
  /// DA.
  final double? highestPrice;
  final double? lowestPrice;

  /// One row per region (the dashboard table).
  final List<MarketAreaPrice> areas;

  /// Cities and provinces, A to Z (the map's default pins).
  final List<MarketAreaPrice> places;

  /// Provinces with a price of their own or a town's, A to Z. None in NCR.
  final List<MarketProvince> provinces;

  /// Every DA market with a price at its region's latest date.
  final List<MarketAreaPrice> markets;

  /// Markets of [regionName], at that region's latest date.
  List<MarketAreaPrice> marketsIn(String regionName) =>
      markets.where((m) => m.regionName == regionName).toList(growable: false);

  /// The dearest and cheapest markets today. Null when DA prices none.
  MarketAreaPrice? get highestMarket => markets.isEmpty ? null : markets.reduce((a, b) => b.avgPrice > a.avgPrice ? b : a);
  MarketAreaPrice? get lowestMarket => markets.isEmpty ? null : markets.reduce((a, b) => b.avgPrice < a.avgPrice ? b : a);

  /// Cities and provinces of [regionName].
  List<MarketAreaPrice> placesIn(String regionName) =>
      places.where((p) => p.regionName == regionName).toList(growable: false);

  /// Provinces of [regionName].
  List<MarketProvince> provincesIn(String regionName) =>
      provinces.where((p) => p.regionName == regionName).toList(growable: false);

  /// The price of [city], which DA and OpenSTAT may spell differently
  /// ("Angeles City", "City of Angeles").
  MarketAreaPrice? cityPrice(String regionName, String city) {
    final wanted = PhAddresses.comparable(city);
    for (final place in places) {
      if (place.level == MarketAreaLevel.city && place.regionName == regionName && PhAddresses.comparable(place.provinceCity) == wanted) return place;
    }
    return null;
  }

  /// Distinct regions with prices, in table order, for the map dropdown.
  List<String> get regionNames =>
      areas.map((a) => a.regionName).toSet().toList(growable: false);
}

/// Reference price shown under a listing's asking price
/// (`GET /api/market/reference?crop=&region=&province=&city=`): the price of
/// the closest place to the seller that has one.
class MarketReference {
  const MarketReference({
    required this.productId,
    required this.name,
    required this.unit,
    this.asOf,
    this.source,
    this.region,
    this.regionAvg,
    this.nationwideAvg,
    this.dtiSrp,
    this.price,
    this.areaLevel,
    this.areaName,
  });

  factory MarketReference.fromJson(Map<String, dynamic> json) {
    return MarketReference(
      productId: (json['market_product_id'] as num).toInt(),
      name: json['name']?.toString() ?? '',
      unit: json['unit_measurement']?.toString() ?? 'kg',
      asOf: DateTime.tryParse(json['as_of']?.toString() ?? ''),
      source: json['source']?.toString(),
      region: json['region']?.toString(),
      regionAvg: (json['region_avg'] as num?)?.toDouble(),
      nationwideAvg: (json['nationwide_avg'] as num?)?.toDouble(),
      dtiSrp: (json['dti_srp'] as num?)?.toDouble(),
      price: (json['price'] as num?)?.toDouble(),
      areaLevel: json['area_level']?.toString(),
      areaName: _nonEmpty(json['area_name']),
    );
  }

  final int productId;
  final String name;
  final String unit;
  final DateTime? asOf;

  /// Source of the figure being compared against; see [marketSourceLabel].
  final String? source;

  /// Seller's region, null when no area in that region has a price.
  final String? region;
  final double? regionAvg;
  final double? nationwideAvg;
  final double? dtiSrp;

  /// The price in [areaName], the closest place to the seller with one: their
  /// city, else province, else region. Null from a server that only compares
  /// by region.
  final double? price;

  /// `city`, `province`, `region` or `national`.
  final String? areaLevel;
  final String? areaName;

  /// The number a listing should be compared against: [price], or from a
  /// server without it the seller's region, otherwise nationwide.
  double? get comparisonPrice => price ?? regionAvg ?? nationwideAvg;

  /// Where [comparisonPrice] is from: "in Angeles City" or "nationwide".
  String get scopeLabel {
    if (price != null) return areaLevel == 'national' || areaName == null ? tr('nationwide') : tr('in {areaName}', {'areaName': areaName});
    return region != null && regionAvg != null ? tr('in {region}', {'region': region}) : tr('nationwide');
  }
}

/// HTTP client for Market Watch. Read-only; nothing here needs a user.
class MarketService {
  MarketService({http.Client? client}) : _client = client ?? apiClient();

  String get _baseUrl => ApiConfig.baseUrl;
  final http.Client _client;

  // Without it the server answers with DA's products and prices only.
  static const _withOpenStat = {'scope': 'all'};

  Future<List<MarketProductSummary>> fetchProducts() async {
    final uri = Uri.parse('$_baseUrl/market/products').replace(queryParameters: _withOpenStat);
    final response = await sendRequest(() => _client.get(uri));
    return (readData(response) as List<dynamic>)
        .whereType<Map<String, dynamic>>()
        .map(MarketProductSummary.fromJson)
        .toList(growable: false);
  }

  Future<MarketProductDetail> fetchProduct(int productId) async {
    final response = await sendRequest(() => _client.get(Uri.parse('$_baseUrl/market/products/$productId').replace(queryParameters: _withOpenStat)));
    return MarketProductDetail.fromJson(readData(response) as Map<String, dynamic>);
  }

  /// One DA market and every commodity's price there. [code] is the
  /// market's [MarketAreaPrice.areaCode]; it holds colons, so it is encoded.
  Future<MarketDetail> fetchMarket(String code) async {
    final uri = Uri.parse('$_baseUrl/market/markets/${Uri.encodeComponent(code)}');
    final response = await sendRequest(() => _client.get(uri));
    return MarketDetail.fromJson(readData(response) as Map<String, dynamic>);
  }

  /// Null when no market product matches the crop (the server answers 404).
  /// [region], [province] and [city] are the seller's, as their address has
  /// them.
  Future<MarketReference?> fetchReference({required String crop, String? region, String? province, String? city}) async {
    final uri = Uri.parse('$_baseUrl/market/reference').replace(queryParameters: {
      'crop': crop,
      for (final (name, value) in [('region', region), ('province', province), ('city', city)])
        if (value != null && value.trim().isNotEmpty) name: value.trim(),
      ..._withOpenStat,
    });
    final response = await sendRequest(() => _client.get(uri));
    if (response.statusCode == 404) return null;
    return MarketReference.fromJson(readData(response) as Map<String, dynamic>);
  }

  void dispose() => _client.close();
}

/// One DA market (`GET /api/market/markets`).
class MarketSummary {
  const MarketSummary({
    required this.areaCode,
    required this.name,
    required this.region,
    required this.regionName,
    this.regionCode,
    this.city,
    this.province,
    this.locationBasis,
    this.latitude,
    this.longitude,
    this.source,
    this.asOf,
    this.commodityCount = 0,
  });

  factory MarketSummary.fromJson(Map<String, dynamic> json) {
    return MarketSummary(
      areaCode: json['area_code']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      region: json['region']?.toString() ?? '',
      regionName: json['region_name']?.toString() ?? '',
      regionCode: _nonEmpty(json['region_code']),
      city: _nonEmpty(json['city']),
      province: _nonEmpty(json['province']),
      locationBasis: _nonEmpty(json['location_basis']),
      latitude: (json['latitude'] as num?)?.toDouble(),
      longitude: (json['longitude'] as num?)?.toDouble(),
      source: _nonEmpty(json['source']),
      asOf: DateTime.tryParse(json['as_of']?.toString() ?? ''),
      commodityCount: (json['commodity_count'] as num?)?.toInt() ?? 0,
    );
  }

  final String areaCode;
  final String name;
  final String region;
  final String regionName;
  final String? regionCode;
  final String? city;
  final String? province;

  /// See [MarketAreaPrice.locationBasis].
  final String? locationBasis;

  /// Only NCR's markets have coordinates; elsewhere use the region's pin.
  final double? latitude;
  final double? longitude;
  final String? source;

  /// Newest date of a current price; null once DA stops listing the market.
  final DateTime? asOf;
  final int commodityCount;

  /// "Quezon City, Metro Manila", or null when the market is not placed.
  String? get location => [city, province].whereType<String>().join(', ').nullIfEmpty;

  /// Placed by hand and not yet checked.
  bool get isLocationApproximate => locationBasis == 'inferred';
}

/// One commodity's current price at a market.
class MarketCommodity {
  const MarketCommodity({
    required this.productId,
    required this.name,
    required this.unit,
    required this.price,
    this.category,
    this.groups = const [],
    this.regionAvg,
    this.vsRegionPct,
    this.changePct,
    this.asOf,
  });

  factory MarketCommodity.fromJson(Map<String, dynamic> json) {
    return MarketCommodity(
      productId: (json['market_product_id'] as num?)?.toInt() ?? 0,
      name: json['name']?.toString() ?? '',
      unit: json['unit_measurement']?.toString() ?? 'kg',
      price: (json['price'] as num?)?.toDouble() ?? 0,
      category: _nonEmpty(json['category']),
      groups: (json['groups'] as List<dynamic>? ?? const []).map((g) => g.toString()).toList(growable: false),
      regionAvg: (json['region_avg'] as num?)?.toDouble(),
      vsRegionPct: (json['vs_region_pct'] as num?)?.toDouble(),
      changePct: (json['change_pct'] as num?)?.toDouble(),
      asOf: DateTime.tryParse(json['as_of']?.toString() ?? ''),
    );
  }

  final int productId;
  final String name;
  final String unit;

  /// This market's price at its region's latest DA date.
  final double price;
  final String? category;
  final List<String> groups;

  /// The region's average that same day.
  final double? regionAvg;

  /// How far [price] is from [regionAvg], in percent.
  final double? vsRegionPct;

  /// Vs this market's own price a week earlier. Null until the service keeps
  /// market history.
  final double? changePct;
  final DateTime? asOf;
}

/// One market and what it prices today (`GET /api/market/markets/:code`).
class MarketDetail extends MarketSummary {
  const MarketDetail({
    required super.areaCode,
    required super.name,
    required super.region,
    required super.regionName,
    required this.commodities,
    super.regionCode,
    super.city,
    super.province,
    super.locationBasis,
    super.latitude,
    super.longitude,
    super.source,
    super.asOf,
    super.commodityCount,
    this.attributionText = daAttributionText,
  });

  factory MarketDetail.fromJson(Map<String, dynamic> json) {
    final summary = MarketSummary.fromJson(json);
    final attribution = json['attribution'];
    return MarketDetail(
      areaCode: summary.areaCode,
      name: summary.name,
      region: summary.region,
      regionName: summary.regionName,
      regionCode: summary.regionCode,
      city: summary.city,
      province: summary.province,
      locationBasis: summary.locationBasis,
      latitude: summary.latitude,
      longitude: summary.longitude,
      source: summary.source,
      asOf: summary.asOf,
      commodityCount: summary.commodityCount,
      attributionText: (attribution is Map ? _nonEmpty(attribution['text']) : null) ?? daAttributionText,
      commodities: (json['commodities'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(MarketCommodity.fromJson)
          .toList(growable: false),
    );
  }

  /// Ordered by category, then name. Empty once DA stops listing the market.
  final List<MarketCommodity> commodities;
  final String attributionText;
}

extension on String {
  String? get nullIfEmpty => isEmpty ? null : this;
}
