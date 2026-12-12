import 'package:flutter/foundation.dart';

import '../../../shared/data/market_service.dart';

/// State for the Market tab: the full product table, narrowed by the search
/// box and the classification chips, in one section per DA category.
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

  /// Null means the "All" chip.
  String? classification;

  /// Sections the user expanded past [collapsedRowLimit].
  final Set<String> expanded = <String>{};

  /// Products whose current figures come from the DA import (vs. the seed).
  int get realDataCount => _all.where((p) => p.isRealData).length;

  /// Newest DA date across products; null until the importer has run.
  DateTime? get latestRealAsOf {
    DateTime? latest;
    for (final p in _all) {
      final date = p.asOf;
      if (p.isRealData && date != null && (latest == null || date.isAfter(latest))) latest = date;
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

  void setClassification(String? value) {
    if (value == classification) return;
    classification = value;
    notifyListeners();
  }

  void toggleExpanded(String section) {
    if (!expanded.remove(section)) {
      expanded.add(section);
    }
    notifyListeners();
  }

  bool _matches(MarketProductSummary product) {
    if (classification != null && product.classification != classification) return false;
    if (query.isEmpty) return true;
    final needle = query.toLowerCase();
    return product.name.toLowerCase().contains(needle) ||
        (product.category?.toLowerCase().contains(needle) ?? false) ||
        product.groups.any((g) => g.toLowerCase().contains(needle));
  }

  /// The section a product is listed under: its DA category, one per
  /// product. Products without one (Kubo's own tables, the seed) fall back
  /// to their classification. Not `groups`: a product can have several.
  static String sectionOf(MarketProductSummary product) => product.category ?? product.classification;

  // DA categories in DA's order, then categories DA may add, then the
  // classifications, then anything else.
  static int _sectionRank(String name) {
    final category = marketCategories.indexOf(name);
    if (category >= 0) return category;
    final classification = marketClassifications.indexOf(name);
    return classification >= 0 ? 200 + classification : 100;
  }

  /// Matching products by section, sections in [_sectionRank] order, only
  /// sections with at least one match. Products keep the server's order.
  List<MapEntry<String, List<MarketProductSummary>>> get grouped {
    final bySection = <String, List<MarketProductSummary>>{};
    for (final product in _all.where(_matches)) {
      bySection.putIfAbsent(sectionOf(product), () => []).add(product);
    }
    final names = bySection.keys.toList()
      ..sort((a, b) {
        final byRank = _sectionRank(a).compareTo(_sectionRank(b));
        return byRank != 0 ? byRank : a.toLowerCase().compareTo(b.toLowerCase());
      });
    return [for (final name in names) MapEntry(name, bySection[name]!)];
  }

  bool get hasData => _all.isNotEmpty;

  @override
  void dispose() {
    _service.dispose();
    super.dispose();
  }
}
