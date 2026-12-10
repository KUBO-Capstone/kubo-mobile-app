import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';

/// The full-width buttons at the bottom of the listing page.
///
/// A null [onPressed] disables the button (greyed out, no tap). [dimmed]
/// greys it out the same way but keeps it tappable: for an action that is
/// blocked for a reason the tap explains, such as an unfinished profile.
///
/// [outlined] draws the secondary action (Message) as a [color] outline with
/// [textColor] text on a white face, so the filled one beside it (Make
/// Offer) reads as the main action.
class ActionButton extends StatelessWidget {
  const ActionButton({
    super.key,
    required this.label,
    required this.color,
    required this.textColor,
    required this.onPressed,
    this.dimmed = false,
    this.outlined = false,
  });

  final String label;
  final Color color;
  final Color textColor;
  final VoidCallback? onPressed;
  final bool dimmed;
  final bool outlined;

  static const _disabledColor = Color(0xFFD5D8D6);
  static const _disabledText = Color(0xFF6F7672);

  @override
  Widget build(BuildContext context) {
    final greyed = dimmed || onPressed == null;
    final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(14));
    final text = Text(
      label,
      style: const TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.w700,
      ),
    );
    if (outlined) {
      return SizedBox(
        height: 52,
        child: OutlinedButton(
          onPressed: onPressed,
          style: OutlinedButton.styleFrom(
            backgroundColor: AppColors.white,
            foregroundColor: greyed ? _disabledText : textColor,
            disabledForegroundColor: _disabledText,
            side: BorderSide(color: greyed ? _disabledColor : color, width: 1.5),
            shape: shape,
          ),
          child: text,
        ),
      );
    }
    return SizedBox(
      height: 52,
      child: ElevatedButton(
        onPressed: onPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor: greyed ? _disabledColor : color,
          foregroundColor: greyed ? _disabledText : textColor,
          disabledBackgroundColor: _disabledColor,
          disabledForegroundColor: _disabledText,
          overlayColor: greyed ? AppColors.black : null,
          elevation: 0,
          shape: shape,
        ),
        child: text,
      ),
    );
  }
}
