import 'package:flutter/material.dart';

import '../../core/constants/app_colors.dart';
import '../../l10n/l10n.dart';

/// The back chevron for the top-left corner of every screen that is not a
/// tab. It goes back the same way the Android back button and the iOS
/// edge swipe do ([Navigator.maybePop]), so a screen that asks before
/// throwing away unsaved changes asks here too, and a screen that hands a
/// result back gets it the same way whichever was used.
class KuboBackButton extends StatelessWidget {
  const KuboBackButton({super.key, this.color = AppColors.black, this.onPressed});

  final Color color;

  /// Instead of popping; for a screen that is the first in its navigator.
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: tr('Back'),
      icon: Icon(Icons.arrow_back_ios_new, size: 18, color: color),
      onPressed: onPressed ?? () => Navigator.of(context).maybePop(),
    );
  }
}
