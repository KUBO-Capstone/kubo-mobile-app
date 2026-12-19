import 'package:flutter/foundation.dart';

import '../../../l10n/l10n.dart';
import '../../../shared/data/market_service.dart';

/// Dashboard (table) or map presentation of one product's area prices.
enum MarketDetailView { dashboard, map }

/// State for one product's price-per-area screen.
class MarketProductController extends ChangeNotifier {
  MarketProductController({required this.productId, MarketService? service})
      : _service = service ?? MarketService();

  final int productId;
  final MarketService _service;

  /// Long label of the region the map opens on when it has data.
  static const _defaultRegionName = 'National Capital Region';

  MarketProductDetail? product;
  bool isLoading = true;
  String? errorMessage;

  MarketDetailView view = MarketDetailView.dashboard;

  /// Region the map is narrowed to (its long name); null shows every region.
  String? selectedRegionName;

  /// Province of the selected region the map is narrowed to, by its code;
  /// null shows the whole region.
  String? selectedProvinceCode;

  /// Area whose card is open under the map.
  MarketAreaPrice? selectedArea;

  Future<void> load() async {
    isLoading = true;
    errorMessage = null;
    notifyListeners();
    try {
      final detail = await _service.fetchProduct(productId);
      product = detail;
      // Default the map to one region so it opens zoomed in on something
      // rather than the whole archipelago - NCR when it has data (all
      // its cities are on the map), otherwise the first alphabetically.
      selectedRegionName ??= detail.regionNames.contains(_defaultRegionName)
          ? _defaultRegionName
          : detail.regionNames.firstOrNull;
      selectedArea = _visibleAreasFor(detail).firstOrNull;
    } catch (error) {
      errorMessage = error.toString().replaceFirst('Exception: ', '');
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  void showView(MarketDetailView next) {
    if (view == next) return;
    view = next;
    notifyListeners();
  }

  void selectRegion(String? regionName) {
    selectedRegionName = regionName;
    selectedProvinceCode = null;
    final detail = product;
    selectedArea = detail == null ? null : _visibleAreasFor(detail).firstOrNull;
    notifyListeners();
  }

  void selectProvince(String? provinceCode) {
    selectedProvinceCode = provinceCode;
    final detail = product;
    selectedArea = detail == null ? null : _visibleAreasFor(detail).firstOrNull;
    notifyListeners();
  }

  /// Provinces to pick from: the selected region's that have prices. Empty
  /// for "All regions" and for NCR, which has no provinces.
  List<MarketProvince> get provinces {
    final region = selectedRegionName;
    return region == null ? const [] : product?.provincesIn(region) ?? const [];
  }

  MarketProvince? get _selectedProvince =>
      provinces.where((p) => p.code == selectedProvinceCode).firstOrNull;

  void selectArea(MarketAreaPrice area) {
    selectedArea = area;
    notifyListeners();
  }

  // "All regions" plots one pin per region at its centroid; a selected region
  // plots its cities and provinces, and a selected province its towns (or
  // itself, when none has a price). Single markets are only in the dashboard's
  // list. Cities averaged from DA's markets have no coordinates outside NCR,
  // so a region with no place to pin falls back to its own centroid pin.
  List<MarketAreaPrice> _visibleAreasFor(MarketProductDetail detail) {
    final province = _selectedProvince;
    if (province != null) return province.towns.isEmpty ? [province.price!] : province.towns;
    final region = selectedRegionName;
    final regions = detail.areas.where((a) => a.hasCoordinates && (region == null || a.regionName == region)).toList(growable: false);
    if (region == null) return regions;
    final placed = detail.placesIn(region).where((a) => a.hasCoordinates).toList(growable: false);
    return placed.isEmpty ? regions : placed;
  }

  /// Why the map shows a province instead of its towns, or the region instead
  /// of its cities and provinces; null when it does show those.
  String? get mapNote {
    final detail = product;
    final province = _selectedProvince;
    if (province != null) {
      return province.towns.isEmpty ? tr('No town prices in {province} yet. Showing the province.', {'province': province.name}) : null;
    }
    final region = selectedRegionName;
    if (detail == null || region == null || detail.placesIn(region).any((a) => a.hasCoordinates)) return null;
    if (provinces.isNotEmpty) return tr('Choose a province to see the prices in its towns.');
    return tr('No city or province prices on the map here yet. Showing the region.');
  }

  /// Pins on the map: the selected province's towns, the selected region's
  /// cities and provinces, or one per region.
  List<MarketAreaPrice> get visibleAreas {
    final detail = product;
    return detail == null ? const [] : _visibleAreasFor(detail);
  }

  @override
  void dispose() {
    _service.dispose();
    super.dispose();
  }
}
