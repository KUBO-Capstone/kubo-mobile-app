import 'package:flutter/material.dart';
import '../../../l10n/l10n.dart';
import '../../../shared/widgets/kubo_pressable.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../../core/constants/app_colors.dart';
import '../../../shared/data/market_service.dart';
import '../../../shared/widgets/kubo_map_controls.dart';
import 'market_price_table.dart';

/// Map view of a product's area prices (PPA 4–6): a region dropdown, a
/// province dropdown under it where the region has provinces, one pin per
/// town, city or province with a price, and the selected place's summary card
/// overlaid at the bottom. Same OSM tiles and camera rules as the explore map.
class MarketPriceMap extends StatefulWidget {
  const MarketPriceMap({
    super.key,
    required this.areas,
    required this.regionNames,
    required this.selectedRegionName,
    required this.selectedArea,
    required this.onRegionChanged,
    required this.onAreaSelected,
    required this.infoCard,
    this.provinces = const [],
    this.selectedProvinceCode,
    this.onProvinceChanged,
    this.filtersCollapsed = false,
    this.onFiltersCollapsedChanged,
    this.note,
  });

  /// Areas currently plotted (already narrowed to the selected region and
  /// province).
  final List<MarketAreaPrice> areas;
  final List<String> regionNames;
  final String? selectedRegionName;
  final MarketAreaPrice? selectedArea;
  final ValueChanged<String?> onRegionChanged;
  final ValueChanged<MarketAreaPrice> onAreaSelected;

  /// Provinces of the selected region to narrow the map to; with none (NCR,
  /// "All regions") there is no province dropdown.
  final List<MarketProvince> provinces;
  final String? selectedProvinceCode;
  final ValueChanged<String?>? onProvinceChanged;

  /// Hides the dropdowns so the map gets their room. A button on the map
  /// then names the places picked, and brings the dropdowns back.
  /// Ignored without [onFiltersCollapsedChanged]; there is then no button.
  final bool filtersCollapsed;
  final ValueChanged<bool>? onFiltersCollapsedChanged;

  /// One line over the top of the map, when it cannot show towns or cities.
  final String? note;

  /// Card drawn over the bottom of the map for [selectedArea].
  final Widget? infoCard;

  @override
  State<MarketPriceMap> createState() => _MarketPriceMapState();
}

class _MarketPriceMapState extends State<MarketPriceMap> {
  final MapController _mapController = MapController();

  // Keeps the pins clear of what is drawn over the map: the filters button
  // (a pin stands 52 above its point), the zoom buttons and the price card.
  static const _fitPadding = EdgeInsets.fromLTRB(40, 108, 90, 200);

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

  /// "CALABARZON · Laguna": what the hidden dropdowns are set to.
  String get _placesPicked {
    final province = widget.provinces.where((p) => p.code == widget.selectedProvinceCode).firstOrNull;
    return [widget.selectedRegionName ?? tr('All Regions'), if (province != null) province.name].join(' · ');
  }

  void _fit() {
    if (!mounted) return;
    final points = _points;
    if (points.isEmpty) return;
    if (points.length == 1) {
      _mapController.move(points.first, 10);
      return;
    }
    _mapController.fitCamera(
      CameraFit.coordinates(coordinates: points, padding: _fitPadding, maxZoom: 11),
    );
  }

  @override
  Widget build(BuildContext context) {
    final points = _points;
    final onFiltersCollapsedChanged = widget.onFiltersCollapsedChanged;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Not animated: the map frames its pins for the size it has once the
        // province dropdown has come or gone.
        if (onFiltersCollapsedChanged == null || !widget.filtersCollapsed)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
            // The dropdowns have a fixed height; very large text would not fit.
            child: MediaQuery.withClampedTextScaling(
              maxScaleFactor: 1.2,
              child: Column(
                children: [
                  _PlaceDropdown(
                    key: const Key('market-region'),
                    allLabel: tr('All Regions'),
                    icon: Icons.location_on_outlined,
                    places: [for (final name in widget.regionNames) (name, name)],
                    selected: widget.selectedRegionName,
                    onChanged: widget.onRegionChanged,
                  ),
                  if (widget.provinces.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    _PlaceDropdown(
                      key: const Key('market-province'),
                      allLabel: tr('All Provinces'),
                      icon: Icons.map_outlined,
                      places: [for (final province in widget.provinces) (province.code, province.name)],
                      selected: widget.selectedProvinceCode,
                      onChanged: widget.onProvinceChanged,
                    ),
                  ],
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
                          child: Text(
                            tr('No mapped prices for this region yet.'),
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
                                    padding: _fitPadding,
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
                                    radius: 6000,
                                    useRadiusInMeter: true,
                                    color: AppColors.green.withValues(alpha: 0.15),
                                    borderColor: AppColors.green,
                                    borderStrokeWidth: 1,
                                  ),
                                ],
                              ),
                            MarkerLayer(
                              markers: [
                                // The selected pin last, on top of its neighbours.
                                for (final area in [
                                  ...widget.areas.where((a) => a != widget.selectedArea),
                                  ...widget.areas.where((a) => a == widget.selectedArea),
                                ])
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
                            RichAttributionWidget(
                              attributions: [TextSourceAttribution(tr('OpenStreetMap contributors'))],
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
                if (widget.infoCard != null)
                  Positioned(
                    left: 12,
                    right: 12,
                    bottom: 12,
                    child: widget.infoCard!,
                  ),
                // Top left, clear of the zoom buttons. Over the card: on a phone
                // held sideways the card reaches this high.
                Positioned(
                  top: 10,
                  left: 12,
                  right: 64,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (onFiltersCollapsedChanged != null) ...[
                        _FiltersToggle(
                          collapsed: widget.filtersCollapsed,
                          placesPicked: _placesPicked,
                          onChanged: onFiltersCollapsedChanged,
                        ),
                        const SizedBox(height: 6),
                      ],
                      if (widget.note != null)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(
                            color: AppColors.white,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: AppColors.border),
                          ),
                          child: Text(widget.note!, style: const TextStyle(color: AppColors.black, fontSize: 11)),
                        ),
                    ],
                  ),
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

/// Hides the dropdowns, or names what they are set to and shows them again.
class _FiltersToggle extends StatelessWidget {
  const _FiltersToggle({required this.collapsed, required this.placesPicked, required this.onChanged});

  final bool collapsed;
  final String placesPicked;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(20),
      side: const BorderSide(color: AppColors.border),
    );
    return Semantics(
      button: true,
      expanded: !collapsed,
      hint: collapsed ? tr('Show filters') : null,
      child: Material(
        color: AppColors.white,
        shape: shape,
        child: InkWell(
          key: const Key('market-filters-toggle'),
          customBorder: shape,
          onTap: () => onChanged(!collapsed),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (collapsed) ...[
                  const Icon(Icons.location_on_outlined, size: 16, color: AppColors.black),
                  const SizedBox(width: 6),
                ],
                Flexible(
                  child: Text(
                    collapsed ? placesPicked : tr('Hide filters'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: AppColors.black, fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                ),
                const SizedBox(width: 4),
                Icon(
                  collapsed ? Icons.keyboard_arrow_down_rounded : Icons.keyboard_arrow_up_rounded,
                  size: 20,
                  color: AppColors.gray,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// One place out of [places], or all of them (null).
class _PlaceDropdown extends StatelessWidget {
  const _PlaceDropdown({
    super.key,
    required this.allLabel,
    required this.icon,
    required this.places,
    required this.selected,
    required this.onChanged,
  });

  final String allLabel;
  final IconData icon;

  /// Value and label of each place.
  final List<(String, String)> places;
  final String? selected;
  final ValueChanged<String?>? onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 42,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.border),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String?>(
          value: selected,
          isExpanded: true,
          icon: const Icon(Icons.keyboard_arrow_down, color: AppColors.gray),
          style: const TextStyle(color: AppColors.black, fontSize: 13, fontWeight: FontWeight.w600),
          items: [
            DropdownMenuItem<String?>(value: null, child: Text(allLabel)),
            for (final (value, label) in places) DropdownMenuItem<String?>(value: value, child: Text(label)),
          ],
          selectedItemBuilder: (context) => [
            for (final label in [allLabel, for (final (_, label) in places) label])
              Row(
                children: [
                  Icon(icon, size: 16, color: AppColors.black),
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
