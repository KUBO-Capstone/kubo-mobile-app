import '../../l10n/l10n.dart';

/// About how far a buyer and a seller are from each other, as the server
/// estimates it: town centres (the seller's farm when it is mapped), a detour
/// factor for the roads, and an average speed. A guide, not a route.
class TripEstimate {
  const TripEstimate({required this.km, required this.minutes, this.sameTown = false});

  /// Estimated road distance in km.
  final double km;

  /// Estimated time on the road.
  final int minutes;

  /// Both ends are the same town centre, so there is no distance to show.
  final bool sameTown;

  /// Up to here the trip is short enough not to mention.
  static const nearKm = 30.0;

  /// Past here fresh produce is at real risk on the way.
  static const farKm = 100.0;

  /// Null when the server sent none (no address on either side yet, a
  /// guest, or the seller's own listing).
  static TripEstimate? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final km = (raw['km'] as num?)?.toDouble();
    final minutes = (raw['minutes'] as num?)?.toInt();
    if (km == null || minutes == null) return null;
    return TripEstimate(km: km, minutes: minutes, sameTown: raw['same_town'] == true);
  }

  TripDistance get distance {
    if (sameTown || km <= nearKm) return TripDistance.near;
    return km <= farKm ? TripDistance.long : TripDistance.far;
  }

  /// "4.5 km", "28 km".
  String get kmLabel => km < 10 ? '${km.toStringAsFixed(1)} km' : '${km.round()} km';

  /// "15 min", "1 hr 45 min", "6 hr": to 5 min under an hour, to 15 after,
  /// since an estimate this rough should not look exact.
  String get durationLabel {
    if (minutes < 60) return tr('{minutes} min', {'minutes': (minutes / 5).round().clamp(1, 12) * 5});
    final rounded = (minutes / 15).round() * 15;
    final hours = rounded ~/ 60;
    final rest = rounded % 60;
    return rest == 0 ? tr('{hours} hr', {'hours': hours}) : tr('{hours} hr {rest} min', {'hours': hours, 'rest': rest});
  }
}

enum TripDistance {
  /// Same town or a short trip.
  near,

  /// Long enough that packing and keeping the produce cool matter.
  long,

  /// Far enough that perishable produce may not arrive in good shape.
  far,
}
