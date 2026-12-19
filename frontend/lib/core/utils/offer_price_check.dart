import '../../l10n/l10n.dart';


/// How far an offer's price may stray from the asking price or the market
/// price before the offer form warns. The warning never blocks the offer: it
/// catches a slipped digit (PHP 5 for PHP 50) and tells the buyer the seller
/// will likely say no.
///
/// Percentages, set at build time:
/// `--dart-define=OFFER_WARN_BELOW_PERCENT=30 --dart-define=OFFER_WARN_ABOVE_PERCENT=30`.
/// 0 turns that side's warning off.
class OfferPriceThresholds {
  const OfferPriceThresholds({this.belowPercent = defaultBelowPercent, this.abovePercent = defaultAbovePercent});

  static const int defaultBelowPercent = int.fromEnvironment('OFFER_WARN_BELOW_PERCENT', defaultValue: 30);
  static const int defaultAbovePercent = int.fromEnvironment('OFFER_WARN_ABOVE_PERCENT', defaultValue: 30);

  /// Warn when the price is more than this many percent under the reference.
  final int belowPercent;

  /// Warn when the price is more than this many percent over the reference.
  final int abovePercent;
}

/// The warning to show under an offer's price, or null when it is within
/// [thresholds] of both the asking price and the market price (each is
/// skipped when unknown). The asking price is checked first, since that is
/// the figure the other side set.
///
/// [marketUnit] is what the market price is per. When it is not [unit] the
/// market check is skipped, as MarketReferenceLine does: a per-piece offer
/// says nothing against a per-kg price.
String? offerPriceWarning({
  required double? price,
  required double? asking,
  double? market,
  String? marketUnit,
  String unit = 'unit',
  bool askingIsMine = false,
  OfferPriceThresholds thresholds = const OfferPriceThresholds(),
}) {
  if (price == null || price <= 0) return null;
  final askingLabel = askingIsMine ? tr('your asking price') : tr('the asking price');
  final comparableMarket = marketUnit == null || marketUnit == unit ? market : null;
  return _compare(price, asking, askingLabel, unit, thresholds, outcome: askingIsMine ? null : tr('The seller may decline it.')) ??
      _compare(price, comparableMarket, tr('the market price'), unit, thresholds);
}

String? _compare(
  double price,
  double? reference,
  String label,
  String unit,
  OfferPriceThresholds thresholds, {
  String? outcome,
}) {
  if (reference == null || reference <= 0) return null;
  final change = (price - reference) / reference * 100;
  final percent = change.abs().round();
  final of = tr('{label} of PHP {reference} / {unit}', {'label': label, 'reference': _money(reference), 'unit': unit});
  if (thresholds.belowPercent > 0 && change < -thresholds.belowPercent) {
    return tr('This is {percent}% below {of}.{outcome}', {'percent': percent, 'of': of, 'outcome': outcome == null ? '' : ' $outcome'});
  }
  if (thresholds.abovePercent > 0 && change > thresholds.abovePercent) {
    return tr('This is {percent}% above {of}. Check the amount before sending.', {'percent': percent, 'of': of});
  }
  return null;
}

/// `120` for whole amounts, `54.33` otherwise (market averages run long).
String _money(double value) =>
    value == value.roundToDouble() ? value.toInt().toString() : value.toStringAsFixed(2);
