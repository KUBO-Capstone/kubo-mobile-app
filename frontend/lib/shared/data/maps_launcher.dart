import 'package:flutter/services.dart';
import 'package:latlong2/latlong.dart';

/// Opens a point in the phone's maps app, through MainActivity's `kubo/maps`
/// channel: Android offers every maps app that takes a geo: link, and falls
/// back to Google Maps in a browser.
class MapsLauncher {
  static const _channel = MethodChannel('kubo/maps');

  /// True when a maps app or the browser opened on [point]; false when
  /// nothing could, or on a platform without the channel. [label] names the
  /// pin in apps that show one.
  static Future<bool> open(LatLng point, {String? label}) async {
    try {
      return await _channel.invokeMethod<bool>('open', {
            'latitude': point.latitude,
            'longitude': point.longitude,
            'label': label,
          }) ??
          false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }
}
