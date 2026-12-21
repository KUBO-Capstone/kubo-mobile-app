import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../../core/constants/app_colors.dart';
import '../../../l10n/l10n.dart';
import '../../../shared/data/maps_launcher.dart';

/// A link that opens [point] in a maps app or the browser, for the buyer to
/// find the farm.
String farmMapLink(LatLng point) =>
    'https://www.google.com/maps/search/?api=1&query=${point.latitude.toStringAsFixed(6)},${point.longitude.toStringAsFixed(6)}';

/// Where a farm pickup order is collected, on a small map, with buttons that
/// open it in a maps app or copy a map link. Only on the order, which only
/// its buyer and seller see.
class FarmPickupMap extends StatelessWidget {
  const FarmPickupMap({super.key, required this.point, this.label});

  final LatLng point;

  /// The pin's name in the maps app, e.g. "Maria Santos's farm".
  final String? label;

  Future<void> _copyLink(BuildContext context, {String? message}) async {
    await Clipboard.setData(ClipboardData(text: farmMapLink(point)));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message ?? tr('Map link copied. Paste it in your maps app.')), duration: const Duration(seconds: 3)),
    );
  }

  // With no maps app or browser to open it, the link is copied instead.
  Future<void> _openInMaps(BuildContext context) async {
    if (await MapsLauncher.open(point, label: label)) return;
    if (!context.mounted) return;
    await _copyLink(context, message: tr('Could not open a maps app, so the map link was copied instead.'));
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: SizedBox(
            height: 160,
            child: FlutterMap(
              options: MapOptions(
                initialCenter: point,
                initialZoom: 15,
                // A glance at where it is; the link is for finding the way.
                interactionOptions: const InteractionOptions(flags: InteractiveFlag.none),
              ),
              children: [
                TileLayer(
                  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                  // Required by the OpenStreetMap tile usage policy.
                  userAgentPackageName: 'com.kubo.app',
                ),
                MarkerLayer(
                  markers: [
                    Marker(
                      point: point,
                      width: 40,
                      height: 40,
                      alignment: Alignment.topCenter,
                      child: const Icon(Icons.location_on, color: AppColors.green, size: 40),
                    ),
                  ],
                ),
                RichAttributionWidget(
                  alignment: AttributionAlignment.bottomLeft,
                  attributions: [TextSourceAttribution(tr('OpenStreetMap contributors'))],
                ),
              ],
            ),
          ),
        ),
        // A Wrap, so the two still fit side by side or stacked on a small
        // phone with large text.
        Wrap(
          spacing: 4,
          children: [
            TextButton.icon(
              key: const ValueKey('farm-pickup-open-maps'),
              onPressed: () => _openInMaps(context),
              icon: const Icon(Icons.directions_outlined, size: 18),
              label: Text(tr('Open in Maps')),
              style: TextButton.styleFrom(foregroundColor: AppColors.green),
            ),
            TextButton.icon(
              key: const ValueKey('farm-pickup-copy-link'),
              onPressed: () => _copyLink(context),
              icon: const Icon(Icons.link_rounded, size: 18),
              label: Text(tr('Copy Map Link')),
              style: TextButton.styleFrom(foregroundColor: AppColors.green),
            ),
          ],
        ),
      ],
    );
  }
}
