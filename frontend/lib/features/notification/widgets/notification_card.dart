import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../l10n/l10n.dart';
import '../../../shared/widgets/kubo_image.dart';
import '../../../shared/widgets/kubo_photo_grid.dart';

/// Builds the compact notification card used in the notification feed.
Widget buildNotificationCard({
  required String title,
  required String message,
  required String date,
  required String time,
  /// The listing's first photo; null when the notification has none.
  String? imageUrl,
  VoidCallback? onTap,
  // Unread cards get a green edge, a dot and a bolder title.
  bool unread = false,
}) {
  return Material(
    color: AppColors.white,
    borderRadius: BorderRadius.circular(8),
    child: InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(8),
    child: Builder(
    builder: (context) => Container(
      // The photo beside the text, or the text when the phone's text size
      // makes it taller: a title, two lines of message and the date.
      height: math.max(
        90,
        22 + kuboLineHeight(context, 16, lineHeight: 1.2) + 4 + 2 * kuboLineHeight(context, 12, lineHeight: 1.25) + 2 + kuboLineHeight(context, 10, lineHeight: 1.1),
      ),
      decoration: BoxDecoration(
        border: Border.all(color: unread ? AppColors.green : AppColors.border, width: unread ? 1.4 : 1),
        borderRadius: BorderRadius.circular(8),
      ),
      padding: const EdgeInsets.fromLTRB(10, 9, 8, 9),
      child: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  if (unread) ...[
                    Semantics(
                      label: tr('Unread'),
                      child: Container(
                        width: 8,
                        height: 8,
                        decoration: const BoxDecoration(color: AppColors.green, shape: BoxShape.circle),
                      ),
                    ),
                    const SizedBox(width: 6),
                  ],
                  Expanded(
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: AppColors.black,
                        fontSize: 16,
                        fontWeight: unread ? FontWeight.w800 : FontWeight.w600,
                        height: 1.2,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                message,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: AppColors.black,
                  fontSize: 12,
                  height: 1.25,
                ),
              ),
              const Spacer(),
              Text(
                '$date, $time',
                style: const TextStyle(
                  color: AppColors.gray,
                  fontSize: 10,
                  height: 1.1,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 10),
        Center(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(5),
            child: imageUrl == null
                ? const _NoImage()
                : KuboImage(imageUrl, width: 70, height: 66, errorIcon: Icons.shopping_cart_outlined),
          ),
        ),
      ],
      ),
    ),
    ),
    ),
  );
}

/// Stands in for the photo when the notification is not about a listing.
class _NoImage extends StatelessWidget {
  const _NoImage();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 70,
      height: 66,
      color: AppColors.softBackground,
      alignment: Alignment.center,
      child: const Icon(Icons.shopping_cart_outlined, color: AppColors.gray, size: 30),
    );
  }
}
