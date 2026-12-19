import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../l10n/l10n.dart';
import '../../../shared/data/market_service.dart';
import '../../../shared/widgets/kubo_photo_grid.dart';
import '../../../shared/widgets/kubo_hide_on_scroll.dart';
import '../../../shared/widgets/kubo_search_field.dart';
import '../../shell/providers/app_shell_controller.dart';
import '../providers/market_watch_controller.dart';
import '../widgets/market_price_table.dart';
import 'market_product_page.dart';

/// Market tab: Market Watch. Reference prices per commodity, nationwide, so a
/// buyer can tell whether a farmer's asking price is above the market. Rows
/// open the product's price-per-area dashboard and map.
class MarketPage extends StatefulWidget {
  const MarketPage({super.key, this.initialLocationLabel = 'Caybiga'});

  /// Route name used by the app shell when opening the market tab.
  static const routeName = '/market';

  /// Current account location carried from onboarding and the home tab.
  final String initialLocationLabel;

  @override
  State<MarketPage> createState() => _MarketPageState();
}

class _MarketPageState extends State<MarketPage> {
  late final MarketWatchController _controller;
  final _searchController = TextEditingController();
  final _scroll = ScrollController();
  final _refreshKey = GlobalKey<RefreshIndicatorState>();
  late final StreamSubscription<AppTab> _reselected;

  @override
  void initState() {
    super.initState();
    _controller = MarketWatchController();
    _controller.load();
    _searchController.addListener(() => _controller.setQuery(_searchController.text));
    // Tapping Market again scrolls back to the top, then refreshes prices.
    _reselected = AppShellController.instance.onReselect(
      AppTab.market,
      () => scrollToTopOr(_scroll, () => _refreshKey.currentState?.show()),
    );
  }

  @override
  void dispose() {
    _reselected.cancel();
    _scroll.dispose();
    _searchController.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _openProduct(MarketProductSummary product) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => MarketProductPage(productId: product.id, productName: product.name)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.white,
      appBar: AppBar(
        backgroundColor: AppColors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        automaticallyImplyLeading: false,
        centerTitle: true,
        // A plain page title. It used to be a green "Dashboard" pill beside the
        // search, which looked tappable and was not; green is kept for things
        // that do something.
        title: Text(
          tr('MARKET DASHBOARD'),
          style: TextStyle(color: AppColors.black, fontSize: 14, fontWeight: FontWeight.w700, letterSpacing: 1.2),
        ),
      ),
      body: SafeArea(
        top: false,
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, _) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
                  child: KuboSearchField(
                    controller: _searchController,
                    hintText: tr('Search something/one product'),
                    onSubmitted: (_) {},
                    onClear: _searchController.clear,
                  ),
                ),
                if (_controller.hasData) ...[
                  _GroupChips(
                    groups: _controller.groups,
                    selected: _controller.group,
                    onSelected: _controller.setGroup,
                  ),
                  const SizedBox(height: 6),
                ],
                MarketTableHeader(labels: [tr('Commodity'), tr('Price Type'), tr('Avg. Price (Php)'), tr('Unit'), '+/-']),
                const Divider(height: 1, color: AppColors.border),
                Expanded(child: _buildTable()),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildTable() {
    if (_controller.isLoading && !_controller.hasData) {
      return const Center(child: CircularProgressIndicator(color: AppColors.green));
    }
    final error = _controller.errorMessage;
    if (error != null && !_controller.hasData) {
      return _Message(text: error, actionLabel: tr('Retry'), onAction: _controller.load);
    }
    final groups = _controller.grouped;
    if (groups.isEmpty) {
      // The list is gone, so nothing can be scrolled up to bring back bars
      // it hid: show them once this frame is drawn.
      final bars = HideOnScrollScope.maybeOf(context);
      if (bars != null && !bars.value) {
        WidgetsBinding.instance.addPostFrameCallback((_) => bars.show());
      }
      return _Message(text: tr('No market products match that search.'));
    }
    return RefreshIndicator(
      key: _refreshKey,
      color: AppColors.green,
      onRefresh: _controller.load,
      child: ListView(
        controller: _scroll,
        physics: const AlwaysScrollableScrollPhysics(),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.only(bottom: 16),
        children: [
          _SourceNote(
            openStatAsOf: _controller.latestFrom(marketSourcePsa),
            daAsOf: _controller.latestFrom(marketSourceDa),
          ),
          for (final group in groups)
            _ProductSection(
              name: tr(group.key.label),
              products: group.value,
              expanded: _controller.isExpanded(group.key),
              onToggle: _controller.canCollapse ? () => _controller.toggleExpanded(group.key) : null,
              onOpen: _openProduct,
            ),
        ],
      ),
    );
  }
}

/// Where the numbers come from and what +/- compares.
class _SourceNote extends StatelessWidget {
  const _SourceNote({required this.openStatAsOf, required this.daAsOf});

  final DateTime? openStatAsOf;
  final DateTime? daAsOf;

  @override
  Widget build(BuildContext context) {
    final live = openStatAsOf != null || daAsOf != null;
    final da = tr('DA Bantay Presyo, {daAsOf} (+/- vs a week earlier)', {'daAsOf': formatDate(daAsOf)});
    final text = openStatAsOf != null
        ? tr('Prices from PSA OpenSTAT, {openStatAsOf} average (+/- vs the month before).' '{da}', {'openStatAsOf': formatMonth(openStatAsOf), 'da': daAsOf == null ? '' : tr(' Where it has no retail price: {da}.', {'da': da})})
        : live
            ? tr('Prices from {da}.', {'da': da})
            : tr('No market prices yet.');
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(live ? Icons.verified_outlined : Icons.info_outline, size: 13, color: AppColors.gray),
          const SizedBox(width: 6),
          Expanded(
            child: Text(text, style: const TextStyle(color: AppColors.gray, fontSize: 10, height: 1.4)),
          ),
        ],
      ),
    );
  }
}

/// One section (a commodity group): header row, up to three products, "See more".
class _ProductSection extends StatelessWidget {
  const _ProductSection({
    required this.name,
    required this.products,
    required this.expanded,
    required this.onToggle,
    required this.onOpen,
  });

  final String name;
  final List<MarketProductSummary> products;
  final bool expanded;

  /// Null when the section cannot be shortened.
  final VoidCallback? onToggle;
  final ValueChanged<MarketProductSummary> onOpen;

  @override
  Widget build(BuildContext context) {
    final limit = MarketWatchController.collapsedRowLimit;
    final visible = expanded ? products : products.take(limit).toList(growable: false);
    final hasMore = onToggle != null && products.length > limit;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          color: AppColors.softBackground,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
          child: Row(
            children: [
              Expanded(
                child: Text(name, style: const TextStyle(color: AppColors.black, fontSize: 12, fontWeight: FontWeight.w700)),
              ),
              Text('${products.length}', style: const TextStyle(color: AppColors.gray, fontSize: 12)),
            ],
          ),
        ),
        for (final product in visible)
          MarketTableRow(
            leading: product.name,
            secondary: product.priceTypeLabel,
            price: product.nationwideAvg,
            unit: product.unit,
            changePct: product.changePct,
            onTap: () => onOpen(product),
          ),
        if (hasMore)
          Center(
            child: TextButton(
              onPressed: onToggle,
              child: Text(
                expanded ? tr('See Less') : tr('See More'),
                style: const TextStyle(color: AppColors.green, fontSize: 11, fontWeight: FontWeight.w600),
              ),
            ),
          ),
      ],
    );
  }
}

/// "All" and one chip per commodity group.
class _GroupChips extends StatelessWidget {
  const _GroupChips({required this.groups, required this.selected, required this.onSelected});

  final List<MarketGroup> groups;
  final MarketGroup? selected;
  final ValueChanged<MarketGroup?> onSelected;

  @override
  Widget build(BuildContext context) {
    final options = <MarketGroup?>[null, ...groups];
    return SizedBox(
      height: kuboChipRowHeight(context, 11, normal: 32),
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        physics: const BouncingScrollPhysics(),
        itemCount: options.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final option = options[index];
          final isSelected = option == selected;
          return ChoiceChip(
            label: Text(
              option == null ? tr('All') : tr(option.label),
              style: TextStyle(
                color: isSelected ? AppColors.white : AppColors.black,
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
            selected: isSelected,
            showCheckmark: false,
            selectedColor: AppColors.green,
            backgroundColor: AppColors.white,
            side: BorderSide(color: isSelected ? AppColors.green : AppColors.border),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            visualDensity: VisualDensity.compact,
            onSelected: (_) => onSelected(option),
          );
        },
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.text, this.actionLabel, this.onAction});

  final String text;
  final String? actionLabel;
  final Future<void> Function()? onAction;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(text, textAlign: TextAlign.center, style: const TextStyle(color: AppColors.gray, fontSize: 14)),
            if (actionLabel != null && onAction != null)
              TextButton(onPressed: onAction, child: Text(actionLabel!)),
          ],
        ),
      ),
    );
  }
}
