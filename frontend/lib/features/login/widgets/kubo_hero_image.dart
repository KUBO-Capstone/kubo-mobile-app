import 'package:flutter/material.dart';

import '../../../core/constants/app_assets.dart';
import '../../../core/constants/app_colors.dart';
import '../../../l10n/l10n.dart';

/// Hero image block used on the login and account-creation screens.
class KuboHeroImage extends StatelessWidget {
  const KuboHeroImage({super.key});

  static const _drawingRatio = 16 / 9;

  /// How much wider than the screen the drawing is.
  static const _enlarged = 1.25;

  @override
  // Shows the main illustration and falls back to a friendly placeholder if the asset is missing.
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 1.0,
      child: Center(
        child: AspectRatio(
          aspectRatio: _drawingRatio / _enlarged,
          child: Image.asset(
            AppAssets.kuboHero,
            // The drawing is wide and on white like the page: a little larger
            // than the screen, so the outer trees run off its sides. Filling the
            // whole square would cut into the house's roof as well.
            fit: BoxFit.cover,
            errorBuilder: (context, error, stackTrace) {
              return DecoratedBox(
                decoration: BoxDecoration(
                  color: AppColors.softBackground,
                  borderRadius: BorderRadius.circular(28),
                ),
                child: Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.cabin_rounded, size: 72, color: AppColors.green),
                      SizedBox(height: 12),
                      Text(
                        tr('Add the Kubo illustration to\nassets/images/bahay-kubo.webp'),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: AppColors.gray,
                          fontSize: 13,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}