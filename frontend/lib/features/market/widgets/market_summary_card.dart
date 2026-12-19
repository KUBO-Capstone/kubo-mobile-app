import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../l10n/l10n.dart';
import '../../../shared/data/market_service.dart';
import 'market_price_table.dart';

/// A product's price in one large number, with the lowest and highest under
/// it: nationwide on the dashboard, or for one [area] on the map.
///
/// On the dashboard it sits straight on the page. Over the map it is a white
/// card that can be minimized to its title and the product, so the pins
/// behind it show: pass [onCollapsedChanged] and keep [collapsed] in the
/// caller, which then keeps the choice while other pins are picked.
class MarketSummaryCard extends StatelessWidget {
  const MarketSummaryCard({
    super.key,
    required this.product,
    this.area,
    this.collapsed = false,
    this.onCollapsedChanged,
  });

  final MarketProductDetail product;

  /// When set, the card describes this area instead of the whole country.
  final MarketAreaPrice? area;

  /// Shows only the title and the product. Ignored unless the card can be
  /// minimized ([onCollapsedChanged] set).
  final bool collapsed;

  /// Called with the new state when the header is tapped. Null: the card
  /// cannot be minimized (the dashboard).
  final ValueChanged<bool>? onCollapsedChanged;

  static const _small = TextStyle(color: AppColors.gray, fontSize: 11, height: 1.45);

  String _peso(double? value) => value == null ? '—' : '₱${formatPeso(value)}';

  @override
  Widget build(BuildContext context) {
    final area = this.area;
    return area == null ? _buildNationwide() : _buildArea(area);
  }

  Widget _buildNationwide() {
    final lowest = product.lowestMarket;
    final highest = product.highestMarket;
    final hasMarkets = lowest != null && highest != null;
    // Without DA markets, the range is across the regions.
    final suffix = product.isMonthly && !hasMarkets ? tr(' regional average') : '';
    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(tr('Nationwide average'), style: _small),
          _BigPrice(price: _peso(product.nationwideAvg), unit: product.unit, changePct: product.changePct, size: 34),
          Text(_caption(product.source, product.asOf), style: _small),
          if (product.dtiSrp != null) Text(tr('DTI SRP {dtiSrp}/{unit}', {'dtiSrp': _peso(product.dtiSrp), 'unit': product.unit}), style: _small),
          const SizedBox(height: 14),
          const Divider(height: 1, color: AppColors.border),
          const SizedBox(height: 12),
          _range(
            lowLabel: tr('Lowest{suffix}', {'suffix': suffix}),
            low: lowest?.avgPrice ?? product.lowestPrice,
            lowAt: lowest,
            highLabel: tr('Highest{suffix}', {'suffix': suffix}),
            high: highest?.avgPrice ?? product.highestPrice,
            highAt: highest,
          ),
          if (hasMarkets && lowest.source != product.source)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(tr('Lowest and highest are market prices from {source}.', {'source': marketSourceLabel(lowest.source)}), style: _small),
            ),
        ],
      ),
    );
  }

  Widget _buildArea(MarketAreaPrice area) {
    final onCollapsedChanged = this.onCollapsedChanged;
    final collapsible = onCollapsedChanged != null;
    final isCollapsed = collapsible && collapsed;
    // OpenSTAT gives one price per area, and so does a single DA market; with
    // several there is a highest and a lowest.
    final isOnePrice = area.isMonthly || area.sampleSize <= 1;

    final Widget header = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(area.title, style: const TextStyle(color: AppColors.black, fontSize: 14, fontWeight: FontWeight.w700)),
              const SizedBox(height: 2),
              Text(product.name, style: _small),
            ],
          ),
        ),
        if (collapsible)
          // Drawn here; the whole header is the tap target (see below).
          Icon(
            isCollapsed ? Icons.keyboard_arrow_up_rounded : Icons.keyboard_arrow_down_rounded,
            color: AppColors.gray,
            size: 24,
          ),
      ],
    );

    final Widget details = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 10),
        Text(
          switch (area.level) {
            MarketAreaLevel.region => tr('Regional average'),
            MarketAreaLevel.province => tr('Provincial average'),
            // OpenSTAT averages a whole city; DA prices the markets it visits
            // there, which in most towns is one.
            MarketAreaLevel.city when area.isMonthly => tr('City average'),
            MarketAreaLevel.city when area.sampleSize > 1 => tr('Average of DA markets here'),
            MarketAreaLevel.city => tr('Price at one DA market here'),
            MarketAreaLevel.market => tr('Price at this market'),
          },
          style: _small,
        ),
        _BigPrice(price: _peso(area.avgPrice), unit: product.unit, changePct: area.changePct, size: 28),
        if (!isOnePrice) ...[
          const SizedBox(height: 8),
          _range(lowLabel: tr('Lowest'), low: area.lowestPrice, highLabel: tr('Highest'), high: area.highestPrice),
        ],
        const SizedBox(height: 10),
        const Divider(height: 1, color: AppColors.border),
        const SizedBox(height: 8),
        Text(
          tr('Nationwide average {nationwideAvg}/{unit}' '{source}', {'nationwideAvg': _peso(product.nationwideAvg), 'unit': product.unit, 'source': area.source == product.source ? '' : ' (${marketSourceLabel(product.source)}, ${formatAsOf(product.asOf, product.source)})'}),
          style: _small,
        ),
        Text(
          '${_caption(area.source, area.asOf ?? product.asOf)}${isOnePrice ? '' : tr(' · {sampleSize} markets', {'sampleSize': area.sampleSize})}',
          style: _small,
        ),
      ],
    );

    // Material and Ink rather than a Container: the header's tap ripple is
    // drawn over the white instead of hidden under it.
    return Material(
      type: MaterialType.transparency,
      child: Ink(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (collapsible)
              Semantics(
                button: true,
                expanded: !isCollapsed,
                hint: isCollapsed ? tr('Show price details') : tr('Minimize to see the map'),
                child: InkWell(
                  key: const Key('market-summary-toggle'),
                  borderRadius: BorderRadius.circular(8),
                  onTap: () => onCollapsedChanged(!isCollapsed),
                  child: header,
                ),
              )
            else
              header,
            // Grows and shrinks rather than jumping, so the eye can follow it.
            AnimatedSize(
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeInOut,
              alignment: Alignment.topCenter,
              child: isCollapsed ? const SizedBox(width: double.infinity) : details,
            ),
          ],
        ),
      ),
    );
  }

  /// "Retail · PSA OpenSTAT, Nov 2026": what the large price is, whose it is
  /// and how recent.
  String _caption(String? source, DateTime? asOf) =>
      [product.priceTypeLabel, '${marketSourceLabel(source)}, ${formatAsOf(asOf, source)}'].where((part) => part.isNotEmpty).join(' · ');

  Widget _range({
    required String lowLabel,
    required double? low,
    required String highLabel,
    required double? high,
    MarketAreaPrice? lowAt,
    MarketAreaPrice? highAt,
  }) =>
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: _RangeEnd(label: lowLabel, price: _peso(low), at: lowAt, icon: Icons.arrow_drop_down, color: AppColors.green)),
          const SizedBox(width: 16),
          Expanded(child: _RangeEnd(label: highLabel, price: _peso(high), at: highAt, icon: Icons.arrow_drop_up, color: Colors.redAccent)),
        ],
      );
}

/// "₱81.30 /kg" in large type, then the change. The change goes to the next
/// line where both do not fit.
class _BigPrice extends StatelessWidget {
  const _BigPrice({required this.price, required this.unit, required this.changePct, required this.size});

  final String price;
  final String unit;
  final double? changePct;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 8,
      children: [
        Text.rich(
          TextSpan(
            text: price,
            style: TextStyle(color: AppColors.black, fontSize: size, height: 1.25, fontWeight: FontWeight.w700),
            children: [
              TextSpan(text: ' /$unit', style: const TextStyle(color: AppColors.gray, fontSize: 14, fontWeight: FontWeight.w400)),
            ],
          ),
        ),
        if (changePct != null) PriceTrendLabel(changePct: changePct, fontSize: 12),
      ],
    );
  }
}

/// The lowest or highest price, its arrow, and the market it is at.
class _RangeEnd extends StatelessWidget {
  const _RangeEnd({required this.label, required this.price, required this.icon, required this.color, this.at});

  final String label;
  final String price;
  final IconData icon;
  final Color color;

  /// Null when the price is not one market's.
  final MarketAreaPrice? at;

  @override
  Widget build(BuildContext context) {
    final at = this.at;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: MarketSummaryCard._small),
        Row(
          children: [
            Flexible(
              child: Text(price, style: const TextStyle(color: AppColors.black, fontSize: 17, height: 1.4, fontWeight: FontWeight.w700)),
            ),
            Icon(icon, size: 20, color: color),
          ],
        ),
        if (at != null) Text('${at.provinceCity}\n${at.region}', style: MarketSummaryCard._small),
      ],
    );
  }
}
