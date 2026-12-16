import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show PlatformException;
import 'package:image_picker/image_picker.dart';

import '../../core/constants/app_colors.dart';
import '../../l10n/l10n.dart';
import 'kubo_video.dart';

enum _PickKind { photo, video }

/// Asks camera or gallery, then picks up to [remaining] photos. Resolves to
/// the picked files (possibly empty), or null when the person backed out.
/// Shows a snackbar when the picker failed or more were picked than fit.
/// With [allowVideo], it also offers to record or choose one video, which
/// is refused (with a snackbar) when over 10 MB.
Future<List<File>?> pickPhotos(
  BuildContext context,
  ImagePicker picker, {
  required int remaining,
  required int max,
  bool allowVideo = false,
}) async {
  if (remaining <= 0) return const <File>[];
  final messenger = ScaffoldMessenger.of(context);
  final choice = await showModalBottomSheet<(ImageSource, _PickKind)>(
    context: context,
    backgroundColor: AppColors.white,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
    builder: (sheetContext) => SafeArea(
      child: Wrap(
        children: [
          ListTile(
            leading: const Icon(Icons.camera_alt_outlined),
            title: Text(tr('Take a Photo')),
            onTap: () => Navigator.of(sheetContext).pop((ImageSource.camera, _PickKind.photo)),
          ),
          ListTile(
            leading: const Icon(Icons.photo_library_outlined),
            title: Text(tr('Choose Photos')),
            subtitle: Text(tr('Up to {remaining} more', {'remaining': remaining})),
            onTap: () => Navigator.of(sheetContext).pop((ImageSource.gallery, _PickKind.photo)),
          ),
          if (allowVideo) ...[
            ListTile(
              leading: const Icon(Icons.videocam_outlined),
              title: Text(tr('Record a Video')),
              subtitle: Text(tr('Up to 10 MB, about a minute of video')),
              onTap: () => Navigator.of(sheetContext).pop((ImageSource.camera, _PickKind.video)),
            ),
            ListTile(
              leading: const Icon(Icons.video_library_outlined),
              title: Text(tr('Choose a Video')),
              subtitle: Text(tr('Up to 10 MB, about a minute of video')),
              onTap: () => Navigator.of(sheetContext).pop((ImageSource.gallery, _PickKind.video)),
            ),
          ],
        ],
      ),
    ),
  );
  if (choice == null) return null;
  final (source, kind) = choice;
  if (kind == _PickKind.video) {
    try {
      // A minute is plenty for showing produce, and keeps most clips under 10 MB.
      final video = await picker.pickVideo(source: source, maxDuration: const Duration(seconds: 60));
      if (video == null) return null;
      final file = File(video.path);
      final tooLarge = await videoTooLargeMessage(file);
      if (tooLarge != null) {
        messenger.showSnackBar(SnackBar(content: Text(tr('{tooLarge} Try a shorter clip.', {'tooLarge': tooLarge}))));
        return null;
      }
      return [file];
    } on PlatformException catch (error) {
      messenger.showSnackBar(SnackBar(content: Text(error.message ?? tr('Could not open your videos.'))));
      return null;
    }
  }
  final List<XFile> picked;
  try {
    // The picker rejects a limit under 2, so the last slot is a single pick.
    if (source == ImageSource.gallery && remaining >= 2) {
      // The server stores photos at most 1600 px on their longest side
      // (backend services/image-processing.ts); sending more only costs data.
      picked = await picker.pickMultiImage(maxWidth: 1600, maxHeight: 1600, imageQuality: 85, limit: remaining);
    } else {
      final single = await picker.pickImage(source: source, maxWidth: 1600, maxHeight: 1600, imageQuality: 85);
      picked = single == null ? const <XFile>[] : [single];
    }
  } on PlatformException catch (error) {
    messenger.showSnackBar(SnackBar(content: Text(error.message ?? tr('Could not open your photos.'))));
    return null;
  }
  // Some platforms ignore the limit.
  final accepted = picked.take(remaining).map((file) => File(file.path)).toList();
  if (accepted.length < picked.length) {
    messenger.showSnackBar(SnackBar(
      content: Text(tr('Only the first {accepted} were added. You can add up to {max} photos.', {'accepted': accepted.length, 'max': max})),
    ));
  }
  return accepted;
}

/// "Add Photos": a horizontal strip of picked photos, each with a × to
/// remove it, and an "+ Add Photo" tile until [max] is reached.
class PhotoPickerStrip extends StatelessWidget {
  const PhotoPickerStrip({
    super.key,
    required this.photos,
    required this.max,
    required this.onAdd,
    required this.onRemove,
    required this.helper,
    this.title = 'Add Photos',
  });

  static const double _tile = 84;

  final List<File> photos;
  final int max;
  final VoidCallback? onAdd;
  final ValueChanged<int>? onRemove;
  final String title;
  final String helper;

  @override
  Widget build(BuildContext context) {
    final canAdd = photos.length < max;
    final decodeWidth = (_tile * MediaQuery.devicePixelRatioOf(context)).round();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            // Wraps rather than overflows with a long title or large text.
            Expanded(
              child: Text(tr(title), style: const TextStyle(color: AppColors.black, fontSize: 14, fontWeight: FontWeight.w700)),
            ),
            const SizedBox(width: 8),
            Text('${photos.length}/$max', style: const TextStyle(color: AppColors.gray, fontSize: 12)),
          ],
        ),
        const SizedBox(height: 4),
        Text(helper, style: const TextStyle(color: AppColors.gray, fontSize: 12)),
        const SizedBox(height: 10),
        SizedBox(
          height: _tile + 8,
          child: ListView(
            scrollDirection: Axis.horizontal,
            // Room for the remove badges that overhang each thumbnail's corner.
            padding: const EdgeInsets.only(top: 8, right: 8),
            clipBehavior: Clip.none,
            children: [
              for (var i = 0; i < photos.length; i++)
                Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      if (isVideoSource(photos[i].path))
                        KuboVideoTile(source: photos[i].path, width: _tile, height: _tile)
                      else
                        ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: Image.file(
                            photos[i],
                            width: _tile,
                            height: _tile,
                            fit: BoxFit.cover,
                            cacheWidth: decodeWidth,
                            semanticLabel: tr('Photo {i}', {'i': i + 1}),
                          ),
                        ),
                      Positioned(
                        top: -8,
                        right: -8,
                        child: Material(
                          color: AppColors.black,
                          shape: const CircleBorder(side: BorderSide(color: AppColors.white, width: 2)),
                          child: InkWell(
                            customBorder: const CircleBorder(),
                            onTap: onRemove == null ? null : () => onRemove!(i),
                            child: Semantics(
                              button: true,
                              label: tr('Remove photo {i}', {'i': i + 1}),
                              child: const Padding(
                                padding: EdgeInsets.all(4),
                                child: Icon(Icons.close, size: 14, color: AppColors.white),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              if (canAdd)
                Material(
                  color: AppColors.softBackground,
                  borderRadius: BorderRadius.circular(10),
                  child: InkWell(
                    onTap: onAdd,
                    borderRadius: BorderRadius.circular(10),
                    child: Container(
                      width: _tile,
                      height: _tile,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: AppColors.border),
                      ),
                      alignment: Alignment.center,
                      // The tile is as large as a photo; large text shrinks
                      // to fit in it.
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.add_a_photo_outlined, size: 24, color: AppColors.gray),
                            SizedBox(height: 4),
                            Text(tr('+ Add Photo'), style: TextStyle(color: AppColors.gray, fontSize: 12, fontWeight: FontWeight.w600)),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
