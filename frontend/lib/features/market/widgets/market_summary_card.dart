import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../shared/data/market_service.dart';
import 'market_price_table.dart';

/// The green gradient card from PPA 3–6: the area's price, highest / lowest,
/// nationwide and SRP for a product, either nationwide (dashboard) or for one
/// area (map).
///
/// Over the map it can be minimized to its title and the product, so the
/// pins behind it show: pass [onCollapsedChanged] and keep [collapsed] in
/// the caller, which then keeps the choice while other pins are picked.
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

  String _peso(double? value) => value == null ? '—' : '₱${formatPeso(value)}/${product.unit}';

  /// The country's highest or lowest price and the market it is at, so it can
  /// be found in the region's list. Without markets, the [fallback] across
  /// the regions.
  Widget _extreme(String which, MarketAreaPrice? market, double? fallback) {
    if (market == null) return _Line(label: product.isMonthly ? '$which Regional Avg.' : '$which Price', value: _peso(fallback));
    final source = market.source == product.source ? '' : ', ${marketSourceLabel(market.source)}';
    return _Line(label: '$which Price', value: '${_peso(market.avgPrice)} (${market.provinceCity}, ${market.region}$source)');
  }

  @override
  Widget build(BuildContext context) {
    final area = this.area;
    final title = area == null ? product.name : area.title;
    // OpenSTAT gives one price per area, and so does a single DA market; with
    // several there is a highest and a lowest.
    final isOnePrice = area != null && (area.isMonthly || area.sampleSize <= 1);
    final source = area?.source ?? product.source;
    final onCollapsedChanged = this.onCollapsedChanged;
    final collapsible = onCollapsedChanged != null;
    final isCollapsed = collapsible && collapsed;

    final Widget header = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(color: AppColors.black, fontSize: 15, fontWeight: FontWeight.w800),
              ),
              if (area != null) ...[
                const SizedBox(height: 4),
                _Line(label: 'Product', value: product.name),
              ],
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
        const SizedBox(height: 8),
        if (area != null)
          _Line(
            label: switch (area.level) {
              MarketAreaLevel.region => 'Regional Avg. Price',
              MarketAreaLevel.province => 'Provincial Avg. Price',
              MarketAreaLevel.city => 'City Avg. Price',
              MarketAreaLevel.market => 'Price at This Market',
            },
            value: _peso(area.avgPrice),
          ),
        if (area == null) ...[
          _extreme('Highest', product.highestMarket, product.highestPrice),
          _extreme('Lowest', product.lowestMarket, product.lowestPrice),
        ] else if (!isOnePrice) ...[
          _Line(label: 'Highest Price', value: _peso(area.highestPrice)),
          _Line(label: 'Lowest Price', value: _peso(area.lowestPrice)),
        ],
        if (area != null && area.level != MarketAreaLevel.market && !area.isMonthly) _Line(label: 'Markets Covered', value: '${area.sampleSize}'),
        const SizedBox(height: 6),
        _Line(
          label: 'Nationwide Avg. Price',
          // Named when the card's own price is from somewhere else.
          value: area == null || area.source == product.source
              ? _peso(product.nationwideAvg)
              : '${_peso(product.nationwideAvg)} (${marketSourceLabel(product.source)}, ${formatAsOf(product.asOf, product.source)})',
        ),
        _Line(label: 'DTI SRP', value: product.dtiSrp == null ? 'Not covered' : _peso(product.dtiSrp)),
        const SizedBox(height: 6),
        _Line(label: 'Group', value: product.group.label),
        _Line(label: 'Price Type', value: product.priceTypeLabel),
        const SizedBox(height: 6),
        // Where the numbers come from, and how recent they are.
        Row(
          children: [
            Icon(
              isMarketData(source) ? Icons.verified_outlined : Icons.help_outline,
              size: 12,
              color: AppColors.gray,
            ),
            const SizedBox(width: 4),
            Expanded(
              child: Text(
                'Source: ${marketSourceLabel(source)}',
                style: const TextStyle(color: AppColors.gray, fontSize: 10),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 8),
            Text(
              'as of ${formatAsOf(area?.asOf ?? product.asOf, source)}',
              style: const TextStyle(color: AppColors.gray, fontSize: 10),
            ),
          ],
        ),
      ],
    );

    // Material and Ink rather than a Container: the header's tap ripple is
    // drawn over the gradient instead of hidden under it.
    return Material(
      type: MaterialType.transparency,
      child: Ink(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [AppColors.white, Color(0xFFDCEFE3)],
          ),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (collapsible)
              Semantics(
                button: true,
                expanded: !isCollapsed,
                hint: isCollapsed ? 'Show price details' : 'Minimize to see the map',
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
}

class _Line extends StatelessWidget {
  const _Line({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: RichText(
        text: TextSpan(
          style: const TextStyle(color: AppColors.black, fontSize: 11, height: 1.35),
          children: [
            TextSpan(text: '$label: ', style: const TextStyle(color: AppColors.gray)),
            TextSpan(text: value, style: const TextStyle(fontWeight: FontWeight.w700)),
          ],
        ),
      ),
    );
  }
}
