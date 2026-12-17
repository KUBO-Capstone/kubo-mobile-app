import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../l10n/l10n.dart';
import '../../../shared/widgets/kubo_back_button.dart';
import '../../../shared/data/market_service.dart';
import '../providers/market_product_controller.dart';
import '../widgets/market_price_map.dart';
import '../widgets/market_price_table.dart';
import '../widgets/market_summary_card.dart';
import '../widgets/region_markets_sheet.dart';
import '../widgets/market_view_pill.dart';

/// One product's price per area (PPA 3–6): a summary card and a region
/// table in Dashboard view, or pins with a region picker in Map view.
class MarketProductPage extends StatefulWidget {
  const MarketProductPage({super.key, required this.productId, required this.productName});

  static const routeName = '/market/product';

  final int productId;

  /// Shown in the header while the detail is still loading.
  final String productName;

  @override
  State<MarketProductPage> createState() => _MarketProductPageState();
}

class _MarketProductPageState extends State<MarketProductPage> {
  late final MarketProductController _controller;

  /// The map's price card is minimized. Kept while other pins are picked:
  /// it was minimized to see the map, and that has not changed.
  bool _mapCardCollapsed = false;

  /// The map's region and province dropdowns are hidden, for the same reason.
  bool _mapFiltersCollapsed = false;

  @override
  void initState() {
    super.initState();
    _controller = MarketProductController(productId: widget.productId);
    _controller.load();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final product = _controller.product;
        final isMap = _controller.view == MarketDetailView.map;

        return Scaffold(
          backgroundColor: AppColors.white,
          appBar: AppBar(
            backgroundColor: AppColors.white,
            surfaceTintColor: Colors.transparent,
            elevation: 0,
            centerTitle: true,
            leading: const KuboBackButton(),
            title: Text(
              product?.name ?? widget.productName,
              style: const TextStyle(color: AppColors.black, fontSize: 14, fontWeight: FontWeight.w700),
            ),
          ),
          body: SafeArea(
            top: false,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                  child: Row(
                    children: [
                      Expanded(
                        child: MarketViewPill(
                          label: tr('Dashboard'),
                          selected: !isMap,
                          onTap: () => _controller.showView(MarketDetailView.dashboard),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: MarketViewPill(
                          label: tr('Map'),
                          selected: isMap,
                          onTap: () => _controller.showView(MarketDetailView.map),
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(child: _buildBody(product, isMap)),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildBody(MarketProductDetail? product, bool isMap) {
    if (_controller.isLoading && product == null) {
      return const Center(child: CircularProgressIndicator(color: AppColors.green));
    }
    final error = _controller.errorMessage;
    if (product == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(error ?? tr('No data for this product.'), textAlign: TextAlign.center, style: const TextStyle(color: AppColors.gray)),
              TextButton(onPressed: _controller.load, child: Text(tr('Retry'))),
            ],
          ),
        ),
      );
    }
    return isMap ? _buildMap(product) : _buildDashboard(product);
  }

  Widget _buildDashboard(MarketProductDetail product) {
    // A region OpenSTAT has no figure for shows DA's, marked.
    bool isFilledIn(MarketAreaPrice area) => product.isMonthly && !area.isMonthly;
    return ListView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: MarketSummaryCard(product: product),
        ),
        const SizedBox(height: 8),
        MarketTableHeader(labels: [tr('Region'), tr('Markets'), tr('Avg. Price (Php)'), tr('Unit'), '+/-']),
        const Divider(height: 1, color: AppColors.border),
        if (product.areas.isEmpty)
          Padding(
            padding: EdgeInsets.all(24),
            child: Text(tr('No area prices recorded yet.'), textAlign: TextAlign.center, style: TextStyle(color: AppColors.gray)),
          ),
        // One row per region: its price, and how many markets DA monitors
        // there. Tapping the count lists those markets.
        for (final area in product.areas)
          MarketTableRow(
            leading: isFilledIn(area) ? '${area.region} *' : area.region,
            secondary: area.sampleSize == 0 ? '—' : '${area.sampleSize} ${area.sampleSize == 1 ? tr('market') : tr('markets')}',
            onSecondaryTap: area.sampleSize == 0 ? null : () => showRegionMarketsSheet(context, product: product, region: area),
            price: area.avgPrice,
            unit: area.unit,
            changePct: area.changePct,
          ),
        if (product.areas.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Text(
              product.isMonthly
                  ? tr('Prices are PSA OpenSTAT monthly {priceType} averages; +/- compares with the month before. ' 'Markets are from DA Bantay Presyo, with their own daily prices.' '{earlier}', {'priceType': tr(product.priceType), 'earlier': product.areas.any(isFilledIn) ? tr('\n* No OpenSTAT price for this region: the average of its DA markets, +/- vs a week earlier.') : ''})
                  : tr('+/- compares with the same region a week earlier. Regions record on different days; ' 'each row shows its own latest date on the map.'),
              style: const TextStyle(color: AppColors.gray, fontSize: 10, height: 1.4),
            ),
          ),
      ],
    );
  }

  Widget _buildMap(MarketProductDetail product) {
    final selected = _controller.selectedArea;
    return MarketPriceMap(
      areas: _controller.visibleAreas,
      regionNames: product.regionNames,
      selectedRegionName: _controller.selectedRegionName,
      selectedArea: selected,
      note: _controller.mapNote,
      onRegionChanged: _controller.selectRegion,
      provinces: _controller.provinces,
      selectedProvinceCode: _controller.selectedProvinceCode,
      onProvinceChanged: _controller.selectProvince,
      filtersCollapsed: _mapFiltersCollapsed,
      onFiltersCollapsedChanged: (collapsed) => setState(() => _mapFiltersCollapsed = collapsed),
      onAreaSelected: _controller.selectArea,
      infoCard: selected == null
          ? null
          : MarketSummaryCard(
              product: product,
              area: selected,
              collapsed: _mapCardCollapsed,
              onCollapsedChanged: (collapsed) => setState(() => _mapCardCollapsed = collapsed),
            ),
    );
  }
}
