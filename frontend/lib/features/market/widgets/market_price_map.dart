import 'package:flutter/material.dart';
import '../../../shared/widgets/kubo_pressable.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../../core/constants/app_colors.dart';
import '../../../shared/data/market_service.dart';
import '../../../shared/widgets/kubo_map_controls.dart';
import '../providers/market_product_controller.dart';
import 'market_price_table.dart';

/// Map view of a product's area prices (PPA 4–6): a region dropdown with a
/// Cities / Markets dropdown beside it, one pin per place with a price, and the
/// selected place's summary card overlaid at the bottom. Same OSM tiles and camera rules as the explore map.
class MarketPriceMap extends StatefulWidget {
  const MarketPriceMap({
    super.key,
    required this.areas,
    required this.regionNames,
    required this.selectedRegionName,
    required this.selectedArea,
    required this.layer,
    required this.onLayerChanged,
    required this.onRegionChanged,
    required this.onAreaSelected,
    required this.infoCard,
    this.note,
  });

  /// Areas currently plotted (already narrowed to the selected region).
  final List<MarketAreaPrice> areas;
  final List<String> regionNames;
  final String? selectedRegionName;
  final MarketAreaPrice? selectedArea;
  final MarketMapLayer layer;
  final ValueChanged<MarketMapLayer> onLayerChanged;
  final ValueChanged<String?> onRegionChanged;
  final ValueChanged<MarketAreaPrice> onAreaSelected;

  /// One line over the top of the map, when the pins are not what was asked.
  final String? note;

  /// Card drawn over the bottom of the map for [selectedArea].
  final Widget? infoCard;

  @override
  State<MarketPriceMap> createState() => _MarketPriceMapState();
}

class _MarketPriceMapState extends State<MarketPriceMap> {
  final MapController _mapController = MapController();

  @override
  void dispose() {
    _mapController.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant MarketPriceMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Same rule as the explore map: initialCameraFit only applies once, so
    // a region change has to move the camera itself. Compare by content.
    if (_signature(oldWidget.areas) != _signature(widget.areas)) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _fit());
    }
  }

  String _signature(List<MarketAreaPrice> areas) =>
      areas.map((a) => '${a.region}|${a.level.name}|${a.provinceCity}').join(',');

  List<LatLng> get _points => [
        for (final area in widget.areas)
          if (area.hasCoordinates) LatLng(area.latitude!, area.longitude!),
      ];

  void _fit() {
    if (!mounted) return;
    final points = _points;
    if (points.isEmpty) return;
    if (points.length == 1) {
      _mapController.move(points.first, 10);
      return;
    }
    _mapController.fitCamera(
      CameraFit.coordinates(coordinates: points, padding: const EdgeInsets.fromLTRB(40, 60, 90, 200), maxZoom: 11),
    );
  }

  @override
  Widget build(BuildContext context) {
    final points = _points;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
          // The row is one line of fixed height; very large text would not fit.
          child: MediaQuery.withClampedTextScaling(
            maxScaleFactor: 1.2,
            child: Row(
              children: [
                Expanded(
                  child: _RegionDropdown(
                    regionNames: widget.regionNames,
                    selected: widget.selectedRegionName,
                    onChanged: widget.onRegionChanged,
                  ),
                ),
                const SizedBox(width: 8),
                _LayerDropdown(
                  layer: widget.layer,
                  // All Regions has one pin per region, whichever is picked.
                  enabled: widget.selectedRegionName != null,
                  onChanged: widget.onLayerChanged,
                ),
              ],
            ),
          ),
        ),
        Expanded(
          child: ClipRRect(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(18)),
            child: Stack(
              children: [
                Positioned.fill(
                  child: points.isEmpty
                      ? Container(
                          color: AppColors.softBackground,
                          alignment: Alignment.center,
                          padding: const EdgeInsets.all(24),
                          child: const Text(
                            'No mapped prices for this region yet.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: AppColors.gray, fontSize: 14),
                          ),
                        )
                      : FlutterMap(
                          mapController: _mapController,
                          options: MapOptions(
                            initialCenter: points.first,
                            initialZoom: 10,
                            initialCameraFit: points.length > 1
                                ? CameraFit.coordinates(
                                    coordinates: points,
                                    padding: const EdgeInsets.fromLTRB(40, 60, 90, 200),
                                    maxZoom: 11,
                                  )
                                : null,
                            // Pan and zoom only; the map never rotates.
                            interactionOptions: kuboMapInteraction,
                            minZoom: kuboMapMinZoom,
                            maxZoom: kuboMapMaxZoom,
                            cameraConstraint: kuboMapBounds,
                            // A resize can leave the view past the limit; put it back.
                            onMapEvent: kuboMapKeepInBounds(_mapController),
                          ),
                          children: [
                            TileLayer(
                              urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                              userAgentPackageName: 'com.example.frontend',
                            ),
                            // Soft halo around the selected area, as in PPA 6.
                            if (widget.selectedArea?.hasCoordinates ?? false)
                              CircleLayer(
                                circles: [
                                  CircleMarker(
                                    point: LatLng(widget.selectedArea!.latitude!, widget.selectedArea!.longitude!),
                                    radius: widget.selectedArea!.level == MarketAreaLevel.market ? 1500 : 6000,
                                    useRadiusInMeter: true,
                                    color: AppColors.green.withValues(alpha: 0.15),
                                    borderColor: AppColors.green,
                                    borderStrokeWidth: 1,
                                  ),
                                ],
                              ),
                            MarkerLayer(
                              markers: [
                                for (final area in widget.areas)
                                  if (area.hasCoordinates)
                                    Marker(
                                      point: LatLng(area.latitude!, area.longitude!),
                                      width: 90,
                                      height: 52,
                                      alignment: Alignment.topCenter,
                                      child: KuboPressable(
                                        onTap: () => widget.onAreaSelected(area),
                                        child: _PricePin(
                                          area: area,
                                          selected: area == widget.selectedArea,
                                        ),
                                      ),
                                    ),
                              ],
                            ),
                            const RichAttributionWidget(
                              attributions: [TextSourceAttribution('OpenStreetMap contributors')],
                            ),
                          ],
                        ),
                ),
                // Top right, clear of the summary card along the bottom.
                if (points.isNotEmpty)
                  Positioned(
                    top: 10,
                    right: 10,
                    child: KuboMapZoomControls(controller: _mapController),
                  ),
                if (widget.note != null)
                  Positioned(
                    top: 10,
                    left: 12,
                    right: 64,
                    child: Align(
                      alignment: Alignment.topLeft,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: AppColors.white,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: Text(widget.note!, style: const TextStyle(color: AppColors.black, fontSize: 11)),
                      ),
                    ),
                  ),
                if (widget.infoCard != null)
                  Positioned(
                    left: 12,
                    right: 12,
                    bottom: 12,
                    child: widget.infoCard!,
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Pin with the area's average price on a label, red when selected to
/// match the wireframe's marker.
class _PricePin extends StatelessWidget {
  const _PricePin({required this.area, required this.selected});

  final MarketAreaPrice area;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final color = selected ? Colors.redAccent : AppColors.green;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.location_on, size: 30, color: color),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          decoration: BoxDecoration(
            color: AppColors.white,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: color),
          ),
          child: Text(
            '₱${formatPeso(area.avgPrice)}',
            // The pin has a fixed size on the map.
            textScaler: TextScaler.noScaling,
            style: TextStyle(color: color, fontSize: 10, fontWeight: FontWeight.w700),
          ),
        ),
      ],
    );
  }
}

/// Look shared by the two dropdowns over the map.
const double _dropdownHeight = 42;
const _dropdownText = TextStyle(color: AppColors.black, fontSize: 13, fontWeight: FontWeight.w600);
const _dropdownArrow = Icon(Icons.keyboard_arrow_down, color: AppColors.gray);
final _dropdownBox = BoxDecoration(
  color: AppColors.white,
  borderRadius: BorderRadius.circular(10),
  border: Border.all(color: AppColors.border),
);

/// Cities or Markets: what a region's pins are.
class _LayerDropdown extends StatelessWidget {
  const _LayerDropdown({required this.layer, required this.enabled, required this.onChanged});

  final MarketMapLayer layer;
  final bool enabled;
  final ValueChanged<MarketMapLayer> onChanged;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: enabled ? 1 : 0.4,
      child: Container(
        height: _dropdownHeight,
        padding: const EdgeInsets.only(left: 12, right: 8),
        decoration: _dropdownBox,
        child: DropdownButtonHideUnderline(
          child: DropdownButton<MarketMapLayer>(
            value: layer,
            icon: _dropdownArrow,
            style: _dropdownText,
            items: const [
              DropdownMenuItem(value: MarketMapLayer.cities, child: Text('Cities')),
              DropdownMenuItem(value: MarketMapLayer.markets, child: Text('Markets')),
            ],
            onChanged: enabled ? (picked) => onChanged(picked ?? layer) : null,
          ),
        ),
      ),
    );
  }
}

class _RegionDropdown extends StatelessWidget {
  const _RegionDropdown({required this.regionNames, required this.selected, required this.onChanged});

  final List<String> regionNames;
  final String? selected;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: _dropdownHeight,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: _dropdownBox,
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String?>(
          value: selected,
          isExpanded: true,
          icon: _dropdownArrow,
          style: _dropdownText,
          items: [
            const DropdownMenuItem<String?>(value: null, child: Text('All Regions')),
            for (final name in regionNames) DropdownMenuItem<String?>(value: name, child: Text(name)),
          ],
          selectedItemBuilder: (context) => [
            for (final label in ['All Regions', ...regionNames])
              Row(
                children: [
                  const Icon(Icons.location_on_outlined, size: 16, color: AppColors.black),
                  const SizedBox(width: 6),
                  // Long names ("Bangsamoro Autonomous Region in Muslim
                  // Mindanao") end in an ellipsis before the arrow.
                  Expanded(
                    child: Text(label, maxLines: 1, softWrap: false, overflow: TextOverflow.ellipsis),
                  ),
                ],
              ),
          ],
          onChanged: onChanged,
        ),
      ),
    );
  }
}
