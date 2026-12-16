import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../l10n/l10n.dart';
import '../../../shared/data/market_service.dart';
import '../../../shared/widgets/kubo_back_button.dart';
import '../widgets/market_price_table.dart';
import 'market_product_page.dart';

/// One DA market: where it is and the current price of every commodity
/// there, by category. Opened from a market in a region's markets sheet.
///
/// +/- here compares the market with its region's average on the same day:
/// the service keeps no market history yet, so a market's change over a
/// week is not known.
class MarketDetailPage extends StatefulWidget {
  const MarketDetailPage({super.key, required this.code, required this.marketName});

  /// The market's area code (`mkt:130000000:quinta-market`).
  final String code;

  /// Shown in the header while the market is still loading.
  final String marketName;

  @override
  State<MarketDetailPage> createState() => _MarketDetailPageState();
}

class _MarketDetailPageState extends State<MarketDetailPage> {
  final MarketService _service = MarketService();
  MarketDetail? _market;
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _service.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final market = await _service.fetchMarket(widget.code);
      if (!mounted) return;
      setState(() => _market = market);
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = error.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.white,
      appBar: AppBar(
        backgroundColor: AppColors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
        leading: const KuboBackButton(),
        title: Text(
          _market?.name ?? widget.marketName,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(color: AppColors.black, fontSize: 14, fontWeight: FontWeight.w700),
        ),
      ),
      body: SafeArea(top: false, child: _buildBody()),
    );
  }

  Widget _buildBody() {
    final market = _market;
    if (_loading && market == null) {
      return const Center(child: CircularProgressIndicator(color: AppColors.green));
    }
    if (market == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_error ?? tr('No data for this market.'), textAlign: TextAlign.center, style: const TextStyle(color: AppColors.gray)),
              TextButton(onPressed: _load, child: Text(tr('Retry'))),
            ],
          ),
        ),
      );
    }
    final sections = groupCommoditiesByCategory(market.commodities);
    return RefreshIndicator(
      color: AppColors.green,
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          // A refresh that failed keeps the prices already shown, and says
          // so; _load clears it when the next try starts.
          if (_error != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.error_outline, size: 14, color: Colors.redAccent),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      tr("Couldn't refresh: {error}", {'error': _error}),
                      style: const TextStyle(color: Colors.redAccent, fontSize: 12),
                    ),
                  ),
                ],
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: _MarketHeader(market: market),
          ),
          if (market.commodities.isEmpty)
            Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                tr('DA no longer lists prices for this market.'),
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.gray),
              ),
            )
          else ...[
            MarketTableHeader(labels: [tr('Commodity'), tr('Region Avg.'), tr('Price (Php)'), tr('Unit'), tr('vs Region')]),
            const Divider(height: 1, color: AppColors.border),
            for (final section in sections) ...[
              _SectionHeading(name: section.key, count: section.value.length),
              for (final commodity in section.value)
                MarketTableRow(
                  leading: commodity.name,
                  secondary: commodity.regionAvg == null ? '—' : '₱${formatPeso(commodity.regionAvg!)}',
                  price: commodity.price,
                  unit: commodity.unit,
                  changePct: commodity.vsRegionPct,
                  onTap: commodity.productId <= 0
                      ? null
                      : () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => MarketProductPage(productId: commodity.productId, productName: commodity.name),
                            ),
                          ),
                ),
            ],
            Padding(
              padding: EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Text(
                tr("vs Region compares this market's price with its region's average on the same day."),
                style: TextStyle(color: AppColors.gray, fontSize: 10, height: 1.4),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// [commodities] by category, in the order they come (the server orders them
/// by category, then name). A commodity without one goes under "Other".
List<MapEntry<String, List<MarketCommodity>>> groupCommoditiesByCategory(List<MarketCommodity> commodities) {
  final byCategory = <String, List<MarketCommodity>>{};
  for (final commodity in commodities) {
    byCategory.putIfAbsent(commodity.category ?? 'Other', () => []).add(commodity);
  }
  final other = byCategory.remove('Other');
  return [...byCategory.entries, if (other != null) MapEntry('Other', other)];
}

class _MarketHeader extends StatelessWidget {
  const _MarketHeader({required this.market});

  final MarketDetail market;

  @override
  Widget build(BuildContext context) {
    final location = market.location;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.softBackground,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(market.name, style: const TextStyle(color: AppColors.black, fontSize: 16, fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.only(top: 1),
                child: Icon(Icons.location_on_outlined, size: 14, color: AppColors.gray),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  [location ?? tr('Location unknown'), if (market.regionName.isNotEmpty) market.regionName].join(' · '),
                  style: const TextStyle(color: AppColors.black, fontSize: 12),
                ),
              ),
            ],
          ),
          if (location != null && market.isLocationApproximate)
            Padding(
              padding: EdgeInsets.only(left: 18, top: 2),
              child: Text(tr('Approximate location'), style: TextStyle(color: AppColors.gray, fontSize: 10)),
            ),
          const SizedBox(height: 6),
          Text(
            market.asOf == null
                ? tr('No current prices')
                : tr('As of {asOf} · {commodities} ' '{commodities2}', {'asOf': formatDate(market.asOf), 'commodities': market.commodities.length, 'commodities2': market.commodities.length == 1 ? tr('commodity') : tr('commodities')}),
            style: const TextStyle(color: AppColors.gray, fontSize: 12),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              const Icon(Icons.verified_outlined, size: 12, color: AppColors.gray),
              const SizedBox(width: 4),
              Expanded(
                child: Text(market.attributionText, style: const TextStyle(color: AppColors.gray, fontSize: 10)),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SectionHeading extends StatelessWidget {
  const _SectionHeading({required this.name, required this.count});

  final String name;
  final int count;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppColors.softBackground,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
      child: Row(
        children: [
          Expanded(
            child: Text(name, style: const TextStyle(color: AppColors.black, fontSize: 12, fontWeight: FontWeight.w700)),
          ),
          Text('$count', style: const TextStyle(color: AppColors.gray, fontSize: 12)),
        ],
      ),
    );
  }
}
