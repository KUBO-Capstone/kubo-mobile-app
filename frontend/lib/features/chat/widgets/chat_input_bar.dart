import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../l10n/l10n.dart';

/// Composer pinned to the bottom of the chat: photo button, text field, send.
/// The field grows with what is typed, up to five lines, then scrolls.
class ChatInputBar extends StatelessWidget {
  const ChatInputBar({
    super.key,
    required this.controller,
    required this.onSend,
    required this.sending,
    this.onAttachPhoto,
    this.sendingPhoto = false,
    this.uploadProgress,
    this.uploadingVideo = false,
    this.focusNode,
  });

  /// Lets the chat keep the newest message in view while the keyboard is up.
  final FocusNode? focusNode;

  final TextEditingController controller;
  final VoidCallback onSend;

  /// Disables the send button while a message is in flight.
  final bool sending;

  /// Picks and sends a photo; null hides the button.
  final VoidCallback? onAttachPhoto;

  /// A photo is uploading: the photo button shows progress instead.
  final bool sendingPhoto;

  /// How much of that upload has gone up, 0 to 1; shown over the field as
  /// "Sending video… 45%", since a video can take a while on rural data.
  final double? uploadProgress;
  final bool uploadingVideo;

  @override
  Widget build(BuildContext context) {
    // The whole bar counts as the field, so sending or adding a photo keeps
    // the keyboard up for the next message.
    return TextFieldTapRegion(
      child: SafeArea(
        top: false,
        child: Container(
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
          decoration: const BoxDecoration(
            color: AppColors.white,
            border: Border(top: BorderSide(color: AppColors.border)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (sendingPhoto && uploadProgress != null)
                _UploadProgress(progress: uploadProgress!, video: uploadingVideo),
              Row(
                // The buttons stay level with the last line as the field grows.
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  if (onAttachPhoto != null)
                    sendingPhoto
                        ? SizedBox(
                          width: 48,
                          height: 44,
                          child: Center(
                            child: SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: AppColors.green,
                                value: uploadProgress,
                              ),
                            ),
                          ),
                        )
                        : IconButton(
                          tooltip: tr('Send a photo'),
                          onPressed: onAttachPhoto,
                          icon: const Icon(
                            Icons.image_outlined,
                            color: AppColors.green,
                          ),
                        ),
                  Expanded(
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 44),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.softBackground,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: AppColors.border),
                      ),
                      // No `alignment` here: an aligned Container grows to all the
                      // height it is offered, which in an unbounded slot is the whole
                      // screen. The box is as tall as the text, 1 to 5 lines.
                      child: TextField(
                        controller: controller,
                        focusNode: focusNode,
                        minLines: 1,
                        maxLines: 5,
                        keyboardType: TextInputType.multiline,
                        // Enter starts a new line; the send button sends.
                        textInputAction: TextInputAction.newline,
                        textCapitalization: TextCapitalization.sentences,
                        decoration: InputDecoration(
                          hintText: tr('Write a message'),
                          hintStyle: TextStyle(
                            color: AppColors.gray,
                            fontSize: 13,
                          ),
                          border: InputBorder.none,
                          isDense: true,
                          contentPadding: EdgeInsets.zero,
                        ),
                        style: const TextStyle(
                          color: AppColors.black,
                          fontSize: 13,
                          height: 1.35,
                        ),
                      ),
                    ),
                  ),
                  ValueListenableBuilder<TextEditingValue>(
                    valueListenable: controller,
                    builder: (_, value, __) {
                      final canSend = !sending && value.text.trim().isNotEmpty;
                      return IconButton(
                        tooltip: tr('Send'),
                        onPressed: canSend ? onSend : null,
                        icon: Icon(
                          Icons.send_outlined,
                          color: canSend ? AppColors.green : AppColors.gray,
                        ),
                      );
                    },
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// "Sending video… 45%" over a thin bar, above the message field.
class _UploadProgress extends StatelessWidget {
  const _UploadProgress({required this.progress, required this.video});

  final double progress;
  final bool video;

  @override
  Widget build(BuildContext context) {
    final percent = (progress * 100).round();
    final done = percent >= 100;
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            done
                ? tr('Finishing up…')
                : tr('Sending {photo}… {percent}%', {'photo': video ? tr('video') : tr('photo'), 'percent': percent}),
            style: const TextStyle(
              color: AppColors.black,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),
          ClipRRect(
            borderRadius: BorderRadius.circular(2),
            child: LinearProgressIndicator(
              // Indeterminate once the bytes are up and the server is storing it.
              value: done ? null : progress,
              minHeight: 4,
              color: AppColors.green,
              backgroundColor: AppColors.border,
            ),
          ),
        ],
      ),
    );
  }
}
