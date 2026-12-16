import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../l10n/l10n.dart';
import '../../../shared/data/order_service.dart';
import '../../../shared/data/review_service.dart';
import '../../../shared/widgets/kubo_back_button.dart';
import '../../../shared/widgets/kubo_discard_changes.dart';
import '../../../shared/widgets/kubo_star_rating.dart';
import '../../../shared/widgets/photo_picker_strip.dart';
import '../../../shared/widgets/kubo_undo_snackbar.dart';
import '../../chat/widgets/counter_offer_dialog.dart' show formatAmount;
import '../../login/services/auth_service.dart';

/// Rates the other party on a delivered order. Pops with the posted
/// [ReviewRecord], or null when the user backs out.
class WriteReviewPage extends StatefulWidget {
  const WriteReviewPage({super.key, required this.order, this.initialRating = 0, this.service});

  final OrderRecord order;

  /// Pre-selected stars, e.g. from tapping a star on the order page.
  final int initialRating;

  /// Injected in tests; a real client otherwise.
  final ReviewService? service;

  @override
  State<WriteReviewPage> createState() => _WriteReviewPageState();
}

class _WriteReviewPageState extends State<WriteReviewPage> {
  static const _maxComment = 1000;
  // Every tag is praise, so they only make sense for a decent rating.
  static const _minRatingForTags = 3;

  late final ReviewService _service = widget.service ?? ReviewService();
  final _comment = TextEditingController();
  final _picker = ImagePicker();
  final Set<String> _tags = <String>{};
  late int _rating = widget.initialRating.clamp(0, 5);
  bool _submitting = false;

  /// How much of the photos and videos has gone up, 0 to 1, while they
  /// upload; the submit button shows it.
  double? _uploadProgress;

  /// Photos picked on this device, in the order they will show.
  final List<File> _photos = <File>[];

  /// Server paths of [_photos] once uploaded, so a retry after a failed
  /// post does not upload them again.
  List<String>? _uploadedPhotos;

  /// Something entered that leaving would lose.
  bool get _hasDraft =>
      !_submitting &&
      (_rating != widget.initialRating.clamp(0, 5) || _comment.text.trim().isNotEmpty || _photos.isNotEmpty || _tags.isNotEmpty);

  int get _userId => AuthService.currentUserId ?? 0;
  bool get _reviewingSeller => widget.order.isBuyer(_userId);
  String get _otherName => widget.order.counterpartyName(_userId);
  List<ReviewTag> get _tagChoices => _reviewingSeller ? ReviewTags.aboutSeller : ReviewTags.aboutBuyer;

  @override
  void dispose() {
    _comment.dispose();
    if (widget.service == null) _service.dispose();
    super.dispose();
  }

  void _setRating(int value) {
    setState(() {
      _rating = value;
      if (value < _minRatingForTags) _tags.clear();
    });
  }

  Future<void> _addPhoto() async {
    final picked = await pickPhotos(context, _picker, remaining: maxReviewPhotos - _photos.length, max: maxReviewPhotos, allowVideo: true);
    if (picked == null || picked.isEmpty || !mounted) return;
    // Counted again: an Undo may have put a photo back while the picker was open.
    final room = maxReviewPhotos - _photos.length;
    setState(() {
      _photos.addAll(picked.take(room < 0 ? 0 : room));
      _uploadedPhotos = null;
    });
    if (picked.length > room) _showPhotoLimit();
  }

  void _showPhotoLimit() {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(tr('A review can have up to {maxReviewPhotos} photos or videos.', {'maxReviewPhotos': maxReviewPhotos}))),
    );
  }

  void _removePhoto(int index) {
    final photo = _photos[index];
    setState(() {
      _photos.removeAt(index);
      _uploadedPhotos = null;
    });
    showUndoSnackBar(
      context,
      message: tr('Photo removed'),
      onUndo: () {
        if (!mounted || _submitting) return;
        // Its place was filled by a new photo meanwhile.
        if (_photos.length >= maxReviewPhotos) {
          _showPhotoLimit();
          return;
        }
        setState(() {
          _photos.insert(index.clamp(0, _photos.length), photo);
          _uploadedPhotos = null;
        });
      },
    );
  }

  Future<void> _submit() async {
    if (_rating == 0 || _submitting) return;
    FocusScope.of(context).unfocus();
    setState(() => _submitting = true);
    try {
      var photos = _uploadedPhotos;
      if (photos == null && _photos.isNotEmpty) {
        photos = await _service.uploadPhotos(
          orderId: widget.order.id,
          files: List<File>.of(_photos),
          onProgress: (fraction) {
            if (!mounted || (fraction * 100).floor() == ((_uploadProgress ?? 0) * 100).floor()) return;
            setState(() => _uploadProgress = fraction);
          },
        );
        if (mounted) setState(() => _uploadProgress = null);
        if (photos.length != _photos.length) {
          throw Exception(tr('Some photos or videos could not be uploaded. Please use JPG, PNG, or WebP photos, or MP4, MOV, or WebM videos.'));
        }
        _uploadedPhotos = photos;
      }
      final review = await _service.submitReview(
        orderId: widget.order.id,
        rating: _rating,
        comment: _comment.text,
        tags: _tagChoices.map((tag) => tag.key).where(_tags.contains).toList(),
        photos: photos ?? const <String>[],
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(tr('Thanks! Your review of {otherName} is posted.', {'otherName': _otherName}))),
      );
      Navigator.of(context).pop(review);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _uploadProgress = null;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.toString().replaceFirst('Exception: ', ''))),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final order = widget.order;
    // Back (the arrow, Android back, the iOS edge swipe) asks before throwing
    // away a rating or review that has not been posted.
    return ListenableBuilder(
      listenable: _comment,
      builder: (context, child) => KuboUnsavedChangesScope(
        hasUnsavedChanges: _hasDraft,
        message: tr('Your rating and review have not been posted.'),
        child: child!,
      ),
      child: Scaffold(
        backgroundColor: AppColors.white,
        appBar: AppBar(
          backgroundColor: AppColors.white,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          centerTitle: true,
          leading: const KuboBackButton(),
          title: Text(
            tr('RATE YOUR DEAL'),
            style: TextStyle(color: AppColors.black, fontSize: 14, fontWeight: FontWeight.w700, letterSpacing: 1.2),
          ),
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          children: [
            _OrderSummary(order: order, otherName: _otherName, otherIsSeller: _reviewingSeller),
            const SizedBox(height: 28),
            Text(
              _reviewingSeller ? tr('How was your order from {otherName}?', {'otherName': _otherName}) : tr('How was dealing with {otherName}?', {'otherName': _otherName}),
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.black, fontSize: 20, fontWeight: FontWeight.w800, height: 1.25),
            ),
            const SizedBox(height: 16),
            KuboStarRatingInput(value: _rating, onChanged: _setRating),
            const SizedBox(height: 8),
            Text(
              _rating == 0 ? tr('Tap a star to rate') : tr(ratingLabels[_rating]!),
              textAlign: TextAlign.center,
              style: TextStyle(
                color: _rating == 0 ? AppColors.gray : AppColors.black,
                fontSize: 15,
                fontWeight: _rating == 0 ? FontWeight.w400 : FontWeight.w700,
              ),
            ),
            AnimatedSize(
              duration: const Duration(milliseconds: 200),
              alignment: Alignment.topCenter,
              child: _rating >= _minRatingForTags ? _buildTags() : const SizedBox(width: double.infinity),
            ),
            const SizedBox(height: 24),
            Text(
              tr('Tell others about it (Optional)'),
              style: TextStyle(color: AppColors.black, fontSize: 14, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _comment,
              minLines: 4,
              maxLines: 7,
              maxLength: _maxComment,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                hintText: _reviewingSeller
                    ? tr('Was the produce fresh? Did it match the photos? How was the handover?')
                    : tr('Was the buyer on time and easy to deal with?'),
                hintStyle: const TextStyle(color: AppColors.gray, fontSize: 14),
                filled: true,
                fillColor: AppColors.softBackground,
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: const BorderSide(color: AppColors.border),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: const BorderSide(color: AppColors.green, width: 1.4),
                ),
              ),
            ),
            const SizedBox(height: 12),
            PhotoPickerStrip(
              photos: _photos,
              max: maxReviewPhotos,
              onAdd: _submitting ? null : _addPhoto,
              onRemove: _submitting ? null : _removePhoto,
              helper: _reviewingSeller
                  ? tr('Optional: Photos or short videos (up to 10 MB) of the produce or packaging')
                  : tr('Optional: Photos or short videos (up to 10 MB) of the handover'),
              title: tr('Add Photos or Videos'),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                const Icon(Icons.public, size: 14, color: AppColors.gray),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    tr("Your review is public and shows on {otherName}'s profile. You can't edit it later.", {'otherName': _otherName}),
                    style: const TextStyle(color: AppColors.gray, fontSize: 12),
                  ),
                ),
              ],
            ),
          ],
        ),
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
            child: SizedBox(
              height: 52,
              child: FilledButton(
                onPressed: _rating == 0 || _submitting ? null : _submit,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.green,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                child: _submitting && _uploadProgress != null
                    ? Text(
                        _uploadProgress! >= 1 ? tr('Saving photos…') : tr('Uploading photos… {percent}%', {'percent': (_uploadProgress! * 100).round()}),
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                      )
                    : _submitting
                    ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.white))
                    : Text(tr('Submit Review'), style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTags() {
    return Padding(
      padding: const EdgeInsets.only(top: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            tr('What went well? (Optional)'),
            style: TextStyle(color: AppColors.black, fontSize: 14, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final tag in _tagChoices)
                FilterChip(
                  label: Text(tr(tag.label)),
                  selected: _tags.contains(tag.key),
                  onSelected: (selected) => setState(() => selected ? _tags.add(tag.key) : _tags.remove(tag.key)),
                  showCheckmark: false,
                  labelStyle: TextStyle(
                    color: _tags.contains(tag.key) ? AppColors.green : AppColors.black,
                    fontWeight: _tags.contains(tag.key) ? FontWeight.w700 : FontWeight.w500,
                  ),
                  // Material 3 chips ignore selectedColor; color wins.
                  color: WidgetStateProperty.resolveWith(
                    (states) => states.contains(WidgetState.selected)
                        ? AppColors.green.withValues(alpha: 0.1)
                        : AppColors.white,
                  ),
                  shape: StadiumBorder(
                    side: BorderSide(color: _tags.contains(tag.key) ? AppColors.green : AppColors.border),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _OrderSummary extends StatelessWidget {
  const _OrderSummary({required this.order, required this.otherName, required this.otherIsSeller});

  final OrderRecord order;
  final String otherName;
  final bool otherIsSeller;

  @override
  Widget build(BuildContext context) {
    final image = order.productImage;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.softBackground,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: SizedBox(
              width: 56,
              height: 56,
              child: image == null
                  ? const ColoredBox(color: AppColors.border, child: Icon(Icons.eco_outlined, color: AppColors.gray))
                  : Image.network(
                      image,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) =>
                          const ColoredBox(color: AppColors.border, child: Icon(Icons.eco_outlined, color: AppColors.gray)),
                    ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  order.cropName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: AppColors.black, fontSize: 15, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 2),
                Text(
                  '${formatAmount(order.quantity)} ${order.unit} · ${formatPeso(order.total)}',
                  style: const TextStyle(color: AppColors.black, fontSize: 13),
                ),
                const SizedBox(height: 2),
                Text(
                  tr('{by} {otherName} · Order #{id}', {'by': otherIsSeller ? tr('Sold by') : tr('Bought by'), 'otherName': otherName, 'id': order.id}),
                  style: const TextStyle(color: AppColors.gray, fontSize: 12),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
