import 'package:flutter/foundation.dart';

import '../../../shared/data/market_service.dart';

/// Dashboard (table) or map presentation of one product's area prices.
enum MarketDetailView { dashboard, map }

/// What a region on the map is broken into: its cities and provinces, or its
/// DA markets.
enum MarketMapLayer { cities, markets }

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

  MarketMapLayer mapLayer = MarketMapLayer.cities;

  /// Region the map is narrowed to (its long name); null shows every region.
  String? selectedRegionName;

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
      // rather than the whole archipelago - NCR when it has data (its
      // cities and markets are all on the map), otherwise the first alphabetically.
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
    final detail = product;
    selectedArea = detail == null ? null : _visibleAreasFor(detail).firstOrNull;
    notifyListeners();
  }

  void showLayer(MarketMapLayer next) {
    if (mapLayer == next) return;
    mapLayer = next;
    final detail = product;
    selectedArea = detail == null ? null : _visibleAreasFor(detail).firstOrNull;
    notifyListeners();
  }

  void selectArea(MarketAreaPrice area) {
    selectedArea = area;
    notifyListeners();
  }

  // "All regions" plots one pin per region at its centroid; a selected region
  // plots its cities and provinces, or its markets. Places without
  // coordinates cannot be pinned (DA's markets outside NCR, see the service's
  // market-locations.ts), so a region with none placed falls back to its own
  // centroid pin.
  List<MarketAreaPrice> _visibleAreasFor(MarketProductDetail detail) {
    final region = selectedRegionName;
    final regions = detail.areas.where((a) => a.hasCoordinates && (region == null || a.regionName == region)).toList(growable: false);
    if (region == null) return regions;
    final placed = _layerOf(detail, region).where((a) => a.hasCoordinates).toList(growable: false);
    return placed.isEmpty ? regions : placed;
  }

  List<MarketAreaPrice> _layerOf(MarketProductDetail detail, String region) =>
      mapLayer == MarketMapLayer.cities ? detail.placesIn(region) : detail.marketsIn(region);

  /// Why the map shows the region instead of the [mapLayer] asked for; null
  /// when it does show that.
  String? get mapNote {
    final detail = product;
    final region = selectedRegionName;
    if (detail == null || region == null) return null;
    final layer = _layerOf(detail, region);
    if (layer.any((a) => a.hasCoordinates)) return null;
    if (mapLayer == MarketMapLayer.cities) return 'No city prices on the map here yet. Showing the region.';
    return layer.isEmpty
        ? 'DA lists no markets here. Showing the region.'
        : 'These markets have no map location yet. See the list under Dashboard.';
  }

  /// Pins on the map: the selected region's [mapLayer], or one per region.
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
