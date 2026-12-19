import 'package:flutter/foundation.dart';

import '../../../l10n/l10n.dart';
import '../../../shared/data/market_service.dart';

/// State for the Market tab: the full product table, narrowed by the search
/// box and the group chips, in one section per [MarketGroup].
/// Everything is fetched once and filtered locally so typing feels instant.
class MarketWatchController extends ChangeNotifier {
  MarketWatchController({MarketService? service}) : _service = service ?? MarketService();

  /// Rows shown per section before "See more" expands it.
  static const collapsedRowLimit = 3;

  final MarketService _service;

  List<MarketProductSummary> _all = const [];
  bool isLoading = false;
  String? errorMessage;

  String query = '';

  /// The chip picked; null means "All".
  MarketGroup? group;

  /// Sections the user expanded past [collapsedRowLimit].
  final Set<MarketGroup> expanded = <MarketGroup>{};

  /// Newest date of the prices from [source]; null when none are.
  DateTime? latestFrom(String source) {
    DateTime? latest;
    for (final p in _all) {
      final date = p.asOf;
      if (p.source == source && date != null && (latest == null || date.isAfter(latest))) latest = date;
    }
    return latest;
  }

  Future<void> load() async {
    isLoading = true;
    errorMessage = null;
    notifyListeners();
    try {
      _all = await _service.fetchProducts();
    } catch (error) {
      errorMessage = error.toString().replaceFirst('Exception: ', '');
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  void setQuery(String value) {
    final next = value.trim();
    if (next == query) return;
    query = next;
    notifyListeners();
  }

  void setGroup(MarketGroup? value) {
    if (value == group) return;
    group = value;
    notifyListeners();
  }

  /// Whether [section] shows every product: the user opened it, or asked for
  /// it alone, or is searching, where a hidden match would look missing.
  bool isExpanded(MarketGroup section) => group != null || query.isNotEmpty || expanded.contains(section);

  /// Whether "See more" has anything to do.
  bool get canCollapse => group == null && query.isEmpty;

  /// Chips to offer: only groups with a product.
  List<MarketGroup> get groups {
    final present = _all.map((p) => p.group).toSet();
    return MarketGroup.values.where(present.contains).toList(growable: false);
  }

  void toggleExpanded(MarketGroup section) {
    if (!expanded.remove(section)) {
      expanded.add(section);
    }
    notifyListeners();
  }

  bool _matches(MarketProductSummary product) {
    if (group != null && product.group != group) return false;
    if (query.isEmpty) return true;
    final needle = query.toLowerCase();
    return product.name.toLowerCase().contains(needle) ||
        product.group.label.toLowerCase().contains(needle) ||
        tr(product.group.label).toLowerCase().contains(needle) ||
        (product.category?.toLowerCase().contains(needle) ?? false) ||
        product.groups.any((g) => g.toLowerCase().contains(needle));
  }

  /// Matching products by group, in [MarketGroup] order, only groups with a
  /// match. A to Z within each.
  List<MapEntry<MarketGroup, List<MarketProductSummary>>> get grouped {
    final byGroup = <MarketGroup, List<MarketProductSummary>>{};
    for (final product in _all.where(_matches)) {
      byGroup.putIfAbsent(product.group, () => []).add(product);
    }
    return [
      for (final section in MarketGroup.values)
        if (byGroup[section] case final products?)
          MapEntry(section, products..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()))),
    ];
  }

  bool get hasData => _all.isNotEmpty;

  @override
  void dispose() {
    _service.dispose();
    super.dispose();
  }
}
