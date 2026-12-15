import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Grid for cards that are a photo over a few lines of text.
///
/// A fixed `childAspectRatio` makes a card's height follow its width alone,
/// but the text under the photo needs the same room on every phone, and more
/// when the phone's text size is turned up. On a 360-wide phone that left the
/// listing cards 9.6 pixels short. Here the photo follows the card's width
/// and the text gets the room it asks for, so a card fits on any screen.
///
/// Two columns on phones, more on a tablet or a phone on its side.
class KuboPhotoGridDelegate extends SliverGridDelegate {
  const KuboPhotoGridDelegate({
    required this.textHeight,
    this.photoHeightFactor = 1,
    this.mainAxisSpacing = 18,
    this.crossAxisSpacing = 12,
  });

  /// Height of everything under the photo, at the phone's text size.
  final double textHeight;

  /// The photo's height per unit of its width; 1 is a square.
  final double photoHeightFactor;
  final double mainAxisSpacing;
  final double crossAxisSpacing;

  // Wider than this per card and there is room for another column.
  static const double _cardWidth = 230;

  @override
  SliverGridLayout getLayout(SliverConstraints constraints) {
    final width = constraints.crossAxisExtent;
    final columns = math.max(2, width ~/ _cardWidth);
    final cardWidth = math.max(0.0, (width - crossAxisSpacing * (columns - 1)) / columns);
    final cardHeight = cardWidth * photoHeightFactor + textHeight;
    return SliverGridRegularTileLayout(
      crossAxisCount: columns,
      mainAxisStride: cardHeight + mainAxisSpacing,
      crossAxisStride: cardWidth + crossAxisSpacing,
      childMainAxisExtent: cardHeight,
      childCrossAxisExtent: cardWidth,
      reverseCrossAxis: axisDirectionIsReversed(constraints.crossAxisDirection),
    );
  }

  @override
  bool shouldRelayout(KuboPhotoGridDelegate oldDelegate) =>
      textHeight != oldDelegate.textHeight ||
      photoHeightFactor != oldDelegate.photoHeightFactor ||
      mainAxisSpacing != oldDelegate.mainAxisSpacing ||
      crossAxisSpacing != oldDelegate.crossAxisSpacing;
}

/// Height of a row of chips or pills around one line of [fontSize] text:
/// [normal] at the phone's normal text size, taller when it is turned up.
double kuboChipRowHeight(BuildContext context, double fontSize, {required double normal}) =>
    normal + math.max(0, (MediaQuery.textScalerOf(context).scale(fontSize) - fontSize) * 1.45);

/// Height of one line of text of [fontSize] at the phone's text size.
/// [lineHeight] is the style's `height`; without one, fonts take up to about
/// 1.4. Rounded up, as text layout does.
double kuboLineHeight(BuildContext context, double fontSize, {double lineHeight = 1.45}) =>
    (MediaQuery.textScalerOf(context).scale(fontSize) * lineHeight).ceilToDouble();
