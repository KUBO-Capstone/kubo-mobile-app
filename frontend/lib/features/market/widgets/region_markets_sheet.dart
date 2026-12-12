import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../shared/data/market_service.dart';
import 'market_price_table.dart';

/// Lists the markets behind one region row of a product's dashboard, with
/// each market's price, grouped by city.
///
/// DA names its markets but not their cities. The server knows the city of
/// NCR's markets only, so other regions come as one A–Z list, and a market
/// whose city is unknown goes under "Other markets".
Future<void> showRegionMarketsSheet(
  BuildContext context, {
  required MarketProductDetail product,
  required MarketAreaPrice region,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: AppColors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (sheetContext) => SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.75),
        child: RegionMarketsList(product: product, region: region),
      ),
    ),
  );
}

/// A city heading and the markets under it.
class MarketCityGroup {
  const MarketCityGroup(this.city, this.markets);

  /// Null for the markets whose city is unknown.
  final String? city;
  final List<MarketAreaPrice> markets;
}

/// [markets] by city, cities A–Z, then the markets without a city. When no
/// market has a city, one group without a heading.
List<MarketCityGroup> groupMarketsByCity(List<MarketAreaPrice> markets) {
  int byName(MarketAreaPrice a, MarketAreaPrice b) =>
      a.provinceCity.toLowerCase().compareTo(b.provinceCity.toLowerCase());
  final byCity = <String?, List<MarketAreaPrice>>{};
  for (final market in markets) {
    byCity.putIfAbsent(market.city, () => []).add(market);
  }
  final cities = byCity.keys.whereType<String>().toList()
    ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
  return [
    for (final city in cities) MarketCityGroup(city, byCity[city]!..sort(byName)),
    if (byCity.containsKey(null)) MarketCityGroup(null, byCity[null]!..sort(byName)),
  ];
}

class RegionMarketsList extends StatelessWidget {
  const RegionMarketsList({super.key, required this.product, required this.region});

  final MarketProductDetail product;
  final MarketAreaPrice region;

  @override
  Widget build(BuildContext context) {
    final markets = product.marketsIn(region.regionName);
    final groups = groupMarketsByCity(markets);
    final hasCities = groups.any((group) => group.city != null);
    final count = markets.length;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
          child: Text(
            'Markets in ${region.regionName.isEmpty ? region.region : region.regionName}',
            style: const TextStyle(color: AppColors.black, fontSize: 18, fontWeight: FontWeight.w800),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
          child: Text(
            '${product.name} · $count ${count == 1 ? 'market' : 'markets'} · as of ${formatDate(region.asOf)}',
            style: const TextStyle(color: AppColors.gray, fontSize: 13),
          ),
        ),
        const Divider(height: 1, color: AppColors.border),
        if (markets.isEmpty)
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 24, 20, 32),
            child: Text(
              'DA lists no individual markets for this region yet.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.gray, fontSize: 13),
            ),
          )
        else
          Flexible(
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.only(bottom: 12),
              children: [
                for (final group in groups) ...[
                  if (hasCities) _CityHeading(city: group.city ?? 'Other markets', count: group.markets.length),
                  for (final market in group.markets) _MarketTile(market: market),
                ],
              ],
            ),
          ),
      ],
    );
  }
}

class _CityHeading extends StatelessWidget {
  const _CityHeading({required this.city, required this.count});

  final String city;
  final int count;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppColors.softBackground,
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              city,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: AppColors.black, fontSize: 13, fontWeight: FontWeight.w700),
            ),
          ),
          Text('$count', style: const TextStyle(color: AppColors.gray, fontSize: 12)),
        ],
      ),
    );
  }
}

class _MarketTile extends StatelessWidget {
  const _MarketTile({required this.market});

  final MarketAreaPrice market;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 10),
      child: Row(
        children: [
          Expanded(
            child: Text(
              market.provinceCity,
              style: const TextStyle(color: AppColors.black, fontSize: 13),
            ),
          ),
          const SizedBox(width: 12),
          Text(
            '₱${formatPeso(market.avgPrice)} / ${market.unit}',
            style: const TextStyle(color: AppColors.black, fontSize: 13, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}
