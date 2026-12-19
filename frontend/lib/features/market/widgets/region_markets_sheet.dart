import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../l10n/l10n.dart';
import '../../../shared/data/market_service.dart';
import '../screens/market_detail_page.dart';
import 'market_price_table.dart';

/// Lists the markets behind one region row of a product's dashboard, with
/// each market's price, grouped by city. Tapping a market opens its page.
///
/// The markets and their prices are DA's. A city heading also shows the
/// city's own price where there is one: OpenSTAT's, or for cities it does not
/// report (NCR's) the average of the markets listed.
///
/// DA names its markets but not their cities; those come from a hand-kept
/// list on the server. A market it has not placed goes under "Location
/// unknown", and a region with no placed market is one A–Z list.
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
  const MarketCityGroup(this.city, this.province, this.markets);

  /// Null for the markets whose city is unknown.
  final String? city;
  final String? province;
  final List<MarketAreaPrice> markets;
}

/// [markets] by city, cities A–Z, then the markets without a city. A city is
/// told apart by its province too: one region can have two San Joses.
List<MarketCityGroup> groupMarketsByCity(List<MarketAreaPrice> markets) {
  int byText(String a, String b) => a.toLowerCase().compareTo(b.toLowerCase());
  final byPlace = <(String, String)?, List<MarketAreaPrice>>{};
  for (final market in markets) {
    final city = market.city;
    byPlace.putIfAbsent(city == null ? null : (city, market.province ?? ''), () => []).add(market);
  }
  final places = byPlace.keys.whereType<(String, String)>().toList()
    ..sort((a, b) {
      final byCity = byText(a.$1, b.$1);
      return byCity != 0 ? byCity : byText(a.$2, b.$2);
    });
  List<MarketAreaPrice> sorted(List<MarketAreaPrice> list) =>
      list..sort((a, b) => byText(a.provinceCity, b.provinceCity));
  return [
    for (final place in places) MarketCityGroup(place.$1, place.$2.isEmpty ? null : place.$2, sorted(byPlace[place]!)),
    if (byPlace.containsKey(null)) MarketCityGroup(null, null, sorted(byPlace[null]!)),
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
    final asOf = markets.map((m) => m.asOf).nonNulls.fold<DateTime?>(null, (latest, d) => latest == null || d.isAfter(latest) ? d : latest);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
          child: Text(
            tr('Markets in {regionName}', {'regionName': region.regionName.isEmpty ? region.region : region.regionName}),
            style: const TextStyle(color: AppColors.black, fontSize: 18, fontWeight: FontWeight.w800),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
          child: Text(
            '${product.name} · $count ${count == 1 ? tr('market') : tr('markets')}'
            '${asOf == null ? '' : tr(' · DA Bantay Presyo, {asOf}', {'asOf': formatDate(asOf)})}',
            style: const TextStyle(color: AppColors.gray, fontSize: 13),
          ),
        ),
        const Divider(height: 1, color: AppColors.border),
        if (markets.isEmpty)
          Padding(
            padding: EdgeInsets.fromLTRB(20, 24, 20, 32),
            child: Text(
              tr('DA lists no individual markets for this region yet.'),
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
                  if (hasCities)
                    _CityHeading(
                      city: group.city ?? tr('Location unknown'),
                      province: group.province,
                      count: group.markets.length,
                      price: group.city == null ? null : product.cityPrice(region.regionName, group.city!),
                    ),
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
  const _CityHeading({required this.city, required this.province, required this.count, this.price});

  final String city;
  final String? province;
  final int count;
  final MarketAreaPrice? price;

  @override
  Widget build(BuildContext context) {
    final price = this.price;
    return Container(
      color: AppColors.softBackground,
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
      child: Row(
        children: [
          Expanded(
            child: Row(
              children: [
                Flexible(
                  child: Text(
                    city,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: AppColors.black, fontSize: 13, fontWeight: FontWeight.w700),
                  ),
                ),
                if (province != null && province != city) ...[
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      province!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: AppColors.gray, fontSize: 12),
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (price != null)
            Padding(
              padding: const EdgeInsets.only(left: 8),
              child: Text(
                '${price.isMonthly ? 'OpenSTAT' : tr('avg')} ₱${formatPeso(price.avgPrice)}',
                style: const TextStyle(color: AppColors.green, fontSize: 12, fontWeight: FontWeight.w700),
              ),
            ),
          const SizedBox(width: 10),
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
    // Kubo's own tables give markets no code, so there is no page to open.
    final canOpen = market.areaCode.isNotEmpty;
    return InkWell(
      onTap: canOpen
          ? () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => MarketDetailPage(code: market.areaCode, marketName: market.provinceCity),
                ),
              )
          : null,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 10, 12, 10),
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
            SizedBox(
              width: 20,
              child: canOpen ? const Icon(Icons.chevron_right, size: 16, color: AppColors.gray) : null,
            ),
          ],
        ),
      ),
    );
  }
}
