import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/constants/app_colors.dart';
import '../../../l10n/l10n.dart';
import '../../../shared/widgets/kubo_photo_grid.dart';
import '../../../shared/widgets/kubo_back_button.dart';
import '../../../shared/widgets/kubo_page_route.dart';
import '../../../shared/widgets/kubo_undo_snackbar.dart';
import '../../../shared/data/farm_service.dart';
import '../../../shared/data/listing_options.dart';
import '../../../shared/data/listing_service.dart';
import '../../../shared/data/market_service.dart';
import '../../../shared/data/synthetic_records.dart';
import '../../login/services/auth_service.dart';
import '../../profile/screens/farm_location_page.dart';
import '../models/listing_draft.dart';
import '../widgets/listing_draft_strip.dart';
import '../widgets/listing_form_fields.dart';
import '../widgets/listing_photo_row.dart';

/// Create form for new listings, or the edit form when [existing] is given.
///
/// In create mode the seller can open several drafts (one per crop) and
/// post them one at a time with "List it!" or together with "Post all".
/// Pops with the last saved [SyntheticListingRecord], or null when nothing
/// was posted, so the caller knows whether to refresh.
class CreateListingPage extends StatefulWidget {
  const CreateListingPage({super.key, this.existing});

  /// Listing being edited; null means create.
  final SyntheticListingRecord? existing;

  @override
  State<CreateListingPage> createState() => _CreateListingPageState();
}

class _CreateListingPageState extends State<CreateListingPage> {
  static const _maxDrafts = 10;

  final _service = ListingService();
  final _market = MarketService();
  final _farms = FarmService();
  final _picker = ImagePicker();
  final _scrollController = ScrollController();

  late final List<ListingDraft> _drafts;
  int _index = 0;

  bool _saving = false;
  String _savingLabel = '';
  SyntheticListingRecord? _lastSaved;
  bool _dealMethodExpanded = true;

  // The seller's farm, which decides whether farm pickup can be turned on;
  // null when they have none or it could not be loaded.
  FarmAddress? _farm;

  bool get _farmVerified => _farm?.status == FarmStatus.verified && (_farm?.hasPin ?? false);

  // Market Watch price per crop name, null when nothing matched.
  final Map<String, MarketReference?> _references = <String, MarketReference?>{};
  Timer? _referenceDebounce;

  /// The Undo on screen for something done on this form, or null. Closed
  /// with the form, so it is not left over the page underneath, where Undo
  /// could do nothing.
  ScaffoldFeatureController<SnackBar, SnackBarClosedReason>? _undoBar;

  bool get _isEditing => widget.existing != null;
  ListingDraft get _draft => _drafts[_index];

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    _drafts = [existing == null ? ListingDraft() : ListingDraft.fromListing(existing)];
    _lookUpReference(immediately: true);
    unawaited(_loadFarm());
  }

  Future<void> _loadFarm() async {
    final userId = AuthService.currentUserId;
    if (userId == null) return;
    try {
      final farm = await _farms.fetch(userId);
      if (mounted) setState(() => _farm = farm);
    } catch (_) {
      // Without it farm pickup just cannot be turned on; the rest of the
      // form works.
    }
  }

  Future<void> _openFarmLocation() async {
    final userId = AuthService.currentUserId;
    if (userId == null) return;
    final saved = await Navigator.of(context).push<FarmAddress>(
      KuboPageRoute(builder: (_) => FarmLocationPage(userId: userId)),
    );
    if (saved != null && mounted) setState(() => _farm = saved);
  }

  @override
  void dispose() {
    _referenceDebounce?.cancel();
    _undoBar?.close();
    for (final draft in _drafts) {
      draft.dispose();
    }
    _scrollController.dispose();
    _service.dispose();
    _market.dispose();
    _farms.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------------
  // Drafts
  // ---------------------------------------------------------------------

  void _selectDraft(int index) {
    if (index == _index) return;
    FocusScope.of(context).unfocus();
    setState(() => _index = index);
    _scrollToTop();
    _lookUpReference(immediately: true);
  }

  void _addDraft() {
    if (_drafts.length >= _maxDrafts) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _drafts.add(ListingDraft());
      _index = _drafts.length - 1;
    });
    _scrollToTop();
  }

  void _scrollToTop() {
    if (_scrollController.hasClients) _scrollController.jumpTo(0);
  }

  Future<bool> _confirm({required String title, required String message, required String action}) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(onPressed: () => Navigator.of(dialogContext).pop(false), child: Text(tr('Cancel'))),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: TextButton.styleFrom(foregroundColor: listingErrorColor),
            child: Text(action),
          ),
        ],
      ),
    );
    return confirmed == true;
  }

  // Putting details or photos back while listings are posting would change
  // a draft mid-upload (a photo put back would never be uploaded), so that
  // Undo is refused, and says so.
  bool _canUndoNow() {
    if (!_saving) return true;
    _showMessage(tr("Can't undo while listings are posting."));
    return false;
  }

  // No "are you sure": it clears at once and offers Undo for a few seconds.
  void _clearDraft() {
    final draft = _draft;
    if (draft.isBlank) return;
    final restore = draft.captureForUndo();
    setState(draft.clear);
    _showUndo(
      message: tr('Listing {index} cleared', {'index': _index + 1}),
      onUndo: () {
        if (mounted && _drafts.contains(draft) && _canUndoNow()) setState(restore);
      },
    );
  }

  // Deleted at once, with Undo for a few seconds. The draft is only
  // disposed once the Undo is gone unused.
  void _deleteDraft() {
    final index = _index;
    final draft = _drafts[index];
    if (draft.isBlank) {
      setState(() => _removeDraftAt(index));
      return;
    }
    setState(() {
      _drafts.removeAt(index);
      if (_index >= _drafts.length) _index = _drafts.length - 1;
      if (_index < 0) _index = 0;
    });
    var undone = false;
    _showUndo(
      message: tr('Listing {index} deleted', {'index': index + 1}),
      onUndo: () {
        if (!mounted) return;
        undone = true;
        setState(() {
          _drafts.insert(index.clamp(0, _drafts.length), draft);
          _index = index.clamp(0, _drafts.length - 1);
        });
      },
    ).closed.then((_) {
      if (!undone) draft.dispose();
    });
  }

  // Drops a draft once it is posted or deleted; the caller wraps it in setState.
  void _removeDraftAt(int index) {
    _drafts.removeAt(index).dispose();
    if (_index >= _drafts.length) _index = _drafts.length - 1;
    if (_index < 0) _index = 0;
  }

  // Nothing typed that has not been posted, so leaving loses nothing.
  bool get _canLeaveWithoutAsking => !_saving && (_isEditing || _drafts.every((draft) => draft.isBlank));

  Future<void> _close() async {
    if (_saving) return;
    final unsaved = _drafts.where((draft) => !draft.isBlank).length;
    if (!_isEditing && unsaved > 0) {
      final discard = await _confirm(
        title: unsaved == 1 ? tr('Discard this listing?') : tr('Discard {unsaved} drafts?', {'unsaved': unsaved}),
        message: tr('What you entered has not been posted yet.'),
        action: tr('Discard'),
      );
      if (!discard) return;
    }
    if (mounted) Navigator.of(context).pop(_lastSaved);
  }

  // ---------------------------------------------------------------------
  // Photos
  // ---------------------------------------------------------------------

  Future<void> _addPhotos() async {
    final draft = _draft;
    final remaining = draft.remainingPhotoSlots;
    if (remaining <= 0) {
      _showMessage(tr('A listing can have up to {maxListingPhotos} photos.', {'maxListingPhotos': maxListingPhotos}));
      return;
    }
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      backgroundColor: AppColors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (sheetContext) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: Text(tr('Choose from Gallery')),
              subtitle: Text(tr('Up to {remaining} more', {'remaining': remaining})),
              onTap: () => Navigator.of(sheetContext).pop(ImageSource.gallery),
            ),
            ListTile(
              leading: const Icon(Icons.camera_alt_outlined),
              title: Text(tr('Take a Photo')),
              onTap: () => Navigator.of(sheetContext).pop(ImageSource.camera),
            ),
          ],
        ),
      ),
    );
    if (source == null) return;

    final List<XFile> picked;
    try {
      // The picker rejects a limit under 2, so the last slot is a single pick.
      // The server stores photos at most 1600 px on their longest side
      // (backend services/image-processing.ts); sending more only costs data.
      if (source == ImageSource.gallery && remaining >= 2) {
        picked = await _picker.pickMultiImage(maxWidth: 1600, maxHeight: 1600, imageQuality: 85, limit: remaining);
      } else {
        final single = await _picker.pickImage(source: source, maxWidth: 1600, maxHeight: 1600, imageQuality: 85);
        picked = single == null ? const <XFile>[] : [single];
      }
    } on PlatformException catch (error) {
      if (mounted) _showMessage(error.message ?? tr('Could not open your photos.'));
      return;
    }
    if (picked.isEmpty || !mounted) return;
    // Some platforms ignore the limit.
    final accepted = picked.take(draft.remainingPhotoSlots).toList();
    setState(() => draft.photos.addAll(accepted.map((file) => ListingPhoto.local(File(file.path)))));
    if (accepted.length < picked.length) {
      _showMessage(tr('Only the first {accepted} photos were added. A listing can have up to {maxListingPhotos}.', {'accepted': accepted.length, 'maxListingPhotos': maxListingPhotos}));
    }
  }

  Future<void> _editPhoto(int index) async {
    final draft = _draft;
    final action = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: AppColors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (sheetContext) => SafeArea(
        child: Wrap(
          children: [
            if (index > 0)
              ListTile(
                leading: const Icon(Icons.star_outline),
                title: Text(tr('Make Cover Photo')),
                subtitle: Text(tr('Buyers see this one first')),
                onTap: () => Navigator.of(sheetContext).pop('cover'),
              ),
            ListTile(
              leading: const Icon(Icons.delete_outline, color: listingErrorColor),
              title: Text(tr('Remove Photo'), style: TextStyle(color: listingErrorColor)),
              onTap: () => Navigator.of(sheetContext).pop('remove'),
            ),
          ],
        ),
      ),
    );
    if (action == null || !mounted) return;
    late final ListingPhoto photo;
    setState(() {
      photo = draft.photos.removeAt(index);
      if (action == 'cover') draft.photos.insert(0, photo);
    });
    if (action != 'remove') return;
    _showUndo(
      message: tr('Photo removed'),
      onUndo: () {
        if (!mounted || !_drafts.contains(draft) || !_canUndoNow()) return;
        if (draft.remainingPhotoSlots <= 0) {
          _showMessage(tr('The photo was not put back: a listing can have up to {maxListingPhotos} photos.', {'maxListingPhotos': maxListingPhotos}));
          return;
        }
        setState(() => draft.photos.insert(index.clamp(0, draft.photos.length), photo));
      },
    );
  }

  void _reorderPhoto(int from, int to) {
    setState(() => _draft.photos.insert(to, _draft.photos.removeAt(from)));
  }

  // ---------------------------------------------------------------------
  // Pickers
  // ---------------------------------------------------------------------

  Future<void> _pickOption({
    required String title,
    required List<ListingOption> options,
    required String? selected,
    required void Function(String value) apply,
  }) async {
    FocusScope.of(context).unfocus();
    final value = await showListingOptionSheet(context, title: title, options: options, selected: selected);
    if (value != null && mounted) setState(() => apply(value));
  }

  Future<void> _pickHarvestDate() async {
    FocusScope.of(context).unfocus();
    final draft = _draft;
    final today = dateOnly(DateTime.now());
    final first = draft.isPreorder ? today : today.subtract(const Duration(days: 90));
    final last = draft.isPreorder ? today.add(const Duration(days: 365)) : today;
    final current = draft.harvestDate;
    final picked = await showDatePicker(
      context: context,
      initialDate: current != null && !current.isBefore(first) && !current.isAfter(last) ? current : today,
      firstDate: first,
      lastDate: last,
      helpText: draft.isPreorder ? tr('Expected Harvest Date') : tr('Harvest Date'),
    );
    if (picked != null && mounted) setState(() => draft.harvestDate = picked);
  }

  // ---------------------------------------------------------------------
  // Market reference
  // ---------------------------------------------------------------------

  String _referenceKey(ListingDraft draft) => draft.title.text.trim().toLowerCase();

  // Looks up the Market Watch price for the current title so the seller
  // can price against it. Failures stay silent: it is only a hint.
  void _lookUpReference({bool immediately = false}) {
    _referenceDebounce?.cancel();
    final key = _referenceKey(_draft);
    if (key.length < 3 || _references.containsKey(key)) return;
    _referenceDebounce = Timer(immediately ? Duration.zero : const Duration(milliseconds: 600), () async {
      MarketReference? reference;
      try {
        reference = await _market.fetchReference(crop: key);
      } catch (error) {
        debugPrint('Market reference lookup failed: $error');
        return;
      }
      if (mounted) setState(() => _references[key] = reference);
    });
  }

  void _useMarketPrice(MarketReference reference, double price) {
    setState(() {
      _draft.price.text = formatQuantity(double.parse(price.toStringAsFixed(2)));
      if (ListingOptions.units.any((unit) => unit.value == reference.unit)) _draft.unit = reference.unit;
    });
  }

  // ---------------------------------------------------------------------
  // Posting
  // ---------------------------------------------------------------------

  Map<DraftField, String> _errorsFor(ListingDraft draft) => draft.validate(allowZeroQuantity: _isEditing);

  bool _draftHasErrors(int index) => _drafts[index].showErrors && _errorsFor(_drafts[index]).isNotEmpty;

  // Uploads any new photos, then creates or updates the listing.
  Future<SyntheticListingRecord> _save(ListingDraft draft) async {
    final pending = draft.photos.where((photo) => photo.needsUpload).toList();
    if (pending.isNotEmpty) {
      setState(() => _savingLabel = tr('Uploading photos...'));
      final paths = await _service.uploadImages(pending.map((photo) => photo.file!).toList());
      if (paths.length != pending.length) {
        throw Exception(tr('Some photos could not be uploaded. Please use JPG, PNG, or WebP photos.'));
      }
      for (var i = 0; i < pending.length; i++) {
        pending[i].serverPath = paths[i];
      }
    }
    if (mounted) setState(() => _savingLabel = _isEditing ? tr('Saving...') : tr('Posting...'));
    final submission = draft.toSubmission(draft.photos.map((photo) => photo.serverPath!).toList());
    final existing = widget.existing;
    return existing == null
        ? _service.createListing(submission)
        : _service.updateListing(
            productId: existing.productId!,
            listing: submission,
            quantityWhenOpened: existing.availableQuantity,
          );
  }

  bool _ensureSignedIn() {
    if (AuthService.currentUserId != null) return true;
    _showMessage(tr('Please log in before {creating} a listing.', {'creating': _isEditing ? tr('editing') : tr('creating')}));
    return false;
  }

  Future<void> _postCurrent() async {
    FocusScope.of(context).unfocus();
    final draft = _draft;
    if (_errorsFor(draft).isNotEmpty) {
      setState(() => draft.showErrors = true);
      _showMessage(tr('Please complete the details marked in red.'));
      return;
    }
    if (!_ensureSignedIn()) return;
    setState(() => _saving = true);
    try {
      final saved = await _save(draft);
      if (!mounted) return;
      _lastSaved = saved;
      if (_isEditing || _drafts.length == 1) {
        // Edits are confirmed by whoever opened the form.
        if (!_isEditing) _showMessage(tr('"{title}" is now listed.', {'title': saved.title}));
        Navigator.of(context).pop(saved);
        return;
      }
      setState(() => _removeDraftAt(_drafts.indexOf(draft)));
      _showMessage(tr('"{title}" is listed. {drafts} draft{s} left.', {'title': saved.title, 'drafts': _drafts.length, 's': _drafts.length == 1 ? '' : 's'}));
      _lookUpReference(immediately: true);
    } catch (error) {
      if (mounted) _showMessage(_errorText(error));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _postAll() async {
    FocusScope.of(context).unfocus();
    final invalid = <int>[];
    for (var i = 0; i < _drafts.length; i++) {
      if (_errorsFor(_drafts[i]).isNotEmpty) invalid.add(i);
    }
    if (invalid.isNotEmpty) {
      setState(() {
        for (final i in invalid) {
          _drafts[i].showErrors = true;
        }
        _index = invalid.first;
      });
      _showMessage(invalid.length == 1
          ? tr('Listing {first} needs a few more details.', {'first': invalid.first + 1})
          : tr('{invalid} listings need a few more details.', {'invalid': invalid.length}));
      return;
    }
    if (!_ensureSignedIn()) return;

    setState(() => _saving = true);
    var posted = 0;
    final batch = List<ListingDraft>.of(_drafts);
    final total = batch.length;
    try {
      for (final draft in batch) {
        if (!mounted) return;
        setState(() => _index = _drafts.indexOf(draft));
        _lastSaved = await _save(draft);
        posted++;
        if (!mounted) return;
        // The last draft stays: the page pops right after the loop and can
        // still rebuild on its way out, which needs a selected draft.
        if (_drafts.length > 1) setState(() => _removeDraftAt(_drafts.indexOf(draft)));
      }
      if (!mounted) return;
      final postedLabel = tr('Posted {posted} listing{s}.', {'posted': posted, 's': posted == 1 ? '' : 's'});
      // A deleted draft put back with Undo while these were posting was not
      // in the batch. Leaving now would lose it, so the page stays on it.
      final restored = _drafts.where((draft) => !batch.contains(draft)).length;
      if (restored > 0) {
        setState(() {
          for (final draft in batch) {
            final at = _drafts.indexOf(draft);
            if (at >= 0) _removeDraftAt(at);
          }
          _index = 0;
        });
        _showMessage(tr('{postedLabel} {restored} draft{s} left.', {'postedLabel': postedLabel, 'restored': restored, 's': restored == 1 ? '' : 's'}));
        return;
      }
      _showMessage(postedLabel);
      Navigator.of(context).pop(_lastSaved);
    } catch (error) {
      // The draft that failed is selected and stays; earlier ones are posted.
      if (mounted) {
        _showMessage(posted == 0 ? _errorText(error) : tr('Posted {posted} of {total}. {error}', {'posted': posted, 'total': total, 'error': _errorText(error)}));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String _errorText(Object error) => error.toString().replaceFirst('Exception: ', '');

  /// [showUndoSnackBar], remembered as [_undoBar] while it is up.
  ScaffoldFeatureController<SnackBar, SnackBarClosedReason> _showUndo({
    required String message,
    required VoidCallback onUndo,
  }) {
    final bar = showUndoSnackBar(context, message: message, onUndo: onUndo);
    _undoBar = bar;
    bar.closed.then((_) {
      if (_undoBar == bar) _undoBar = null;
    });
    return bar;
  }

  void _showMessage(String message) {
    // Hides an Undo that is up; it is no longer the one to close.
    _undoBar = null;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  // ---------------------------------------------------------------------
  // Build
  // ---------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final draft = _draft;
    final errors = draft.showErrors ? _errorsFor(draft) : const <DraftField, String>{};

    // Whatever was posted goes back to the caller however the form is left.
    KuboPageRoute.resultOnPop<SyntheticListingRecord>(context, () => _lastSaved);
    // Back (the arrow, Android back, the iOS edge swipe) just leaves while
    // nothing would be lost; with drafts typed in it asks first. Rebuilt as
    // the drafts are typed in, so the swipe is never a step behind.
    return ListenableBuilder(
      listenable: Listenable.merge([
        for (final d in _drafts) ...[d.title, d.price, d.quantity, d.description],
      ]),
      builder: (context, child) => PopScope(
        canPop: _canLeaveWithoutAsking,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _close();
        },
        child: child!,
      ),
      child: Scaffold(
        backgroundColor: AppColors.white,
        appBar: AppBar(
          backgroundColor: AppColors.white,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          leading: const KuboBackButton(),
          title: Text(
            _isEditing ? tr('EDIT LISTING') : tr('SELL YOUR PRODUCE'),
            style: const TextStyle(color: AppColors.black, fontSize: 14, fontWeight: FontWeight.w700, letterSpacing: 1.2),
          ),
          centerTitle: true,
          actions: [
            if (!_isEditing && _drafts.length > 1)
              TextButton(
                onPressed: _saving ? null : _postAll,
                style: TextButton.styleFrom(foregroundColor: AppColors.black),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(tr('Post all ({drafts})', {'drafts': _drafts.length}), style: const TextStyle(fontWeight: FontWeight.w800)),
                    const Icon(Icons.chevron_right, size: 20),
                  ],
                ),
              ),
          ],
        ),
        body: AbsorbPointer(
          absorbing: _saving,
          child: ListView(
            controller: _scrollController,
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
            children: [
              if (!_isEditing) ...[
                ListingDraftStrip(
                  drafts: _drafts,
                  selectedIndex: _index,
                  onSelect: _selectDraft,
                  onAdd: _addDraft,
                  hasErrors: _draftHasErrors,
                  maxDrafts: _maxDrafts,
                ),
                const SizedBox(height: 14),
              ],
              _buildHeader(),
              const SizedBox(height: 14),
              ..._buildPhotos(draft, errors),
              const SizedBox(height: 22),
              ..._buildDetails(draft, errors),
              const SizedBox(height: 22),
              ..._buildDescription(draft),
              const SizedBox(height: 22),
              ..._buildPriceAndStock(draft, errors),
              const SizedBox(height: 22),
              ..._buildHarvest(draft, errors),
              const SizedBox(height: 14),
              ..._buildDealMethod(draft, errors),
            ],
          ),
        ),
        bottomNavigationBar: _buildSubmitBar(),
      ),
    );
  }

  Widget _buildHeader() {
    return Row(
      children: [
        Expanded(
          child: Text(
            _isEditing ? tr('Update your produce') : tr('Listing {index}', {'index': _index + 1}),
            style: const TextStyle(color: AppColors.black, fontSize: 24, fontWeight: FontWeight.w800),
          ),
        ),
        if (!_isEditing)
          TextButton(
            onPressed: _clearDraft,
            style: TextButton.styleFrom(foregroundColor: AppColors.green),
            child: Text(tr('Clear Details'), style: TextStyle(fontWeight: FontWeight.w800)),
          ),
        if (!_isEditing && _drafts.length > 1)
          IconButton(
            tooltip: tr('Delete this draft'),
            onPressed: _deleteDraft,
            icon: const Icon(Icons.delete_outline, color: AppColors.black),
          ),
      ],
    );
  }

  List<Widget> _buildPhotos(ListingDraft draft, Map<DraftField, String> errors) {
    return [
      ListingPhotoRow(
        photos: draft.photos,
        onAdd: _addPhotos,
        onPhotoTap: _editPhoto,
        onReorder: _reorderPhoto,
        hasError: errors.containsKey(DraftField.photos),
      ),
      const SizedBox(height: 8),
      Text(
        draft.photos.isEmpty
            ? tr('Add clear photos of your harvest. The first one is the cover.')
            : tr('Tap to edit photos. Long-press and drag to reorder. {photos}/{maxListingPhotos}', {'photos': draft.photos.length, 'maxListingPhotos': maxListingPhotos}),
        style: const TextStyle(color: AppColors.gray, fontSize: 12),
      ),
      ListingFieldError(errors[DraftField.photos]),
    ];
  }

  List<Widget> _buildDetails(ListingDraft draft, Map<DraftField, String> errors) {
    return [
      ListingFieldLabel(tr('Category')),
      ListingPickerField(
        placeholder: tr('Select a category'),
        value: draft.category == null ? null : tr(ListingOptions.labelOf(ListingOptions.categories, draft.category)),
        icon: ListingOptions.categories.where((option) => option.value == draft.category).firstOrNull?.icon,
        hasError: errors.containsKey(DraftField.category),
        onTap: () => _pickOption(
          title: tr('Category'),
          options: ListingOptions.categories,
          selected: draft.category,
          apply: (value) => draft.category = value,
        ),
      ),
      ListingFieldError(errors[DraftField.category]),
      const SizedBox(height: 18),
      ListingFieldLabel(tr('Listing Title')),
      TextField(
        controller: draft.title,
        maxLength: 100,
        textCapitalization: TextCapitalization.sentences,
        decoration: listingInputDecoration(
          hint: tr('e.g. Lakatan bananas, Baguio strawberries'),
          hasError: errors.containsKey(DraftField.title),
        ),
        onChanged: (_) {
          setState(() {});
          _lookUpReference();
        },
      ),
      ListingFieldError(errors[DraftField.title]),
      const SizedBox(height: 18),
      ListingFieldLabel(tr('Quality')),
      ListingPickerField(
        placeholder: tr('Select quality'),
        value: tr(ListingOptions.labelOf(ListingOptions.qualityGrades, draft.qualityGrade)),
        onTap: () => _pickOption(
          title: tr('Quality'),
          options: ListingOptions.qualityGrades,
          selected: draft.qualityGrade,
          apply: (value) => draft.qualityGrade = value,
        ),
      ),
      const SizedBox(height: 18),
      ListingFieldLabel(tr('Farming Method')),
      ListingPickerField(
        placeholder: tr('Select farming method'),
        value: tr(ListingOptions.labelOf(ListingOptions.farmingMethods, draft.farmingMethod)),
        onTap: () => _pickOption(
          title: tr('Farming Method'),
          options: ListingOptions.farmingMethods,
          selected: draft.farmingMethod,
          apply: (value) => draft.farmingMethod = value,
        ),
      ),
    ];
  }

  List<Widget> _buildDescription(ListingDraft draft) {
    return [
      ListingFieldLabel(tr('Description'), optional: true),
      Text(tr('Choose a template'), style: TextStyle(color: AppColors.gray, fontSize: 12)),
      const SizedBox(height: 8),
      SizedBox(
        height: kuboChipRowHeight(context, 13, normal: 40),
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: DescriptionTemplate.values.length,
          separatorBuilder: (_, __) => const SizedBox(width: 8),
          itemBuilder: (_, index) {
            final template = DescriptionTemplate.values[index];
            return ListingChoicePill(
              label: tr(template.label),
              selected: draft.template == template,
              onTap: () => setState(() => draft.applyTemplate(template)),
            );
          },
        ),
      ),
      const SizedBox(height: 10),
      TextField(
        controller: draft.description,
        minLines: 4,
        maxLines: 8,
        maxLength: 2000,
        textCapitalization: TextCapitalization.sentences,
        decoration: listingInputDecoration(
          hint: tr('Variety, size, taste, how it was stored, and anything buyers should know.'),
        ),
        onChanged: (_) => setState(() {}),
      ),
    ];
  }

  List<Widget> _buildPriceAndStock(ListingDraft draft, Map<DraftField, String> errors) {
    final reference = _references[_referenceKey(draft)];
    final marketPrice = reference?.comparisonPrice;
    return [
      ListingFieldLabel(tr('Price')),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: TextField(
              controller: draft.price,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}'))],
              decoration: listingInputDecoration(
                hint: tr('Price of your listing'),
                prefix: 'PHP',
                hasError: errors.containsKey(DraftField.price),
              ),
              onChanged: (_) => setState(() {}),
            ),
          ),
          const SizedBox(width: 10),
          SizedBox(
            width: 120,
            child: ListingPickerField(
              placeholder: tr('Unit'),
              value: tr('per {unit}', {'unit': draft.unit}),
              onTap: () => _pickOption(
                title: tr('Sold per'),
                options: ListingOptions.units,
                selected: draft.unit,
                apply: (value) => draft.unit = value,
              ),
            ),
          ),
        ],
      ),
      ListingFieldError(errors[DraftField.price]),
      if (reference != null && marketPrice != null) _MarketHint(
        reference: reference,
        marketPrice: marketPrice,
        onUse: () => _useMarketPrice(reference, marketPrice),
      ),
      const SizedBox(height: 18),
      ListingFieldLabel(tr('Available Quantity')),
      TextField(
        controller: draft.quantity,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,3}'))],
        decoration: listingInputDecoration(
          hint: tr('How much you have to sell'),
          hasError: errors.containsKey(DraftField.quantity),
          suffix: Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Center(
              widthFactor: 1,
              child: Text(draft.unit, style: const TextStyle(color: AppColors.gray, fontWeight: FontWeight.w700)),
            ),
          ),
        ),
        onChanged: (_) => setState(() {}),
      ),
      ListingFieldError(errors[DraftField.quantity]),
    ];
  }

  List<Widget> _buildHarvest(ListingDraft draft, Map<DraftField, String> errors) {
    final date = draft.harvestDate;
    return [
      ListingSwitchRow(
        title: tr('Pre-order'),
        subtitle: tr('List now, ship to the buyer once it is harvested'),
        value: draft.isPreorder,
        onChanged: (value) => setState(() => draft.setPreorder(value)),
      ),
      const SizedBox(height: 10),
      ListingFieldLabel(draft.isPreorder ? tr('Expected Harvest Date') : tr('Harvest Date'), optional: !draft.isPreorder),
      Row(
        children: [
          Expanded(
            child: ListingPickerField(
              placeholder: draft.isPreorder ? tr('When will it be ready?') : tr('When was it picked?'),
              value: date == null ? null : formatListingDate(date),
              icon: Icons.event_outlined,
              hasError: errors.containsKey(DraftField.harvestDate),
              onTap: _pickHarvestDate,
            ),
          ),
          if (date != null)
            IconButton(
              tooltip: tr('Clear date'),
              onPressed: () => setState(() => draft.harvestDate = null),
              icon: const Icon(Icons.close, color: AppColors.gray),
            ),
        ],
      ),
      ListingFieldError(errors[DraftField.harvestDate]),
    ];
  }

  List<Widget> _buildDealMethod(ListingDraft draft, Map<DraftField, String> errors) {
    return [
      InkWell(
        onTap: () => setState(() => _dealMethodExpanded = !_dealMethodExpanded),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(
            children: [
              Expanded(
                child: Text(tr('Deal Method'), style: TextStyle(color: AppColors.green, fontSize: 16, fontWeight: FontWeight.w800)),
              ),
              Icon(_dealMethodExpanded ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down, color: AppColors.green),
            ],
          ),
        ),
      ),
      if (_dealMethodExpanded) ...[
        ListingSwitchRow(
          title: tr('Meet-up'),
          subtitle: tr('Drop it off at a bagsakan center for the buyer to pick up'),
          icon: Icons.warehouse_outlined,
          value: draft.allowsMeetup,
          onChanged: (value) => setState(() => draft.allowsMeetup = value),
        ),
        ListingSwitchRow(
          title: tr('Delivery'),
          subtitle: tr('You book a courier and share the tracking number'),
          icon: Icons.local_shipping_outlined,
          value: draft.allowsDelivery,
          onChanged: (value) => setState(() => draft.allowsDelivery = value),
        ),
        ..._buildFarmPickup(draft),
      ],
      const Divider(height: 24, color: AppColors.border),
      ListingFieldError(errors[DraftField.dealMethod]),
    ];
  }

  // Farm pickup can be turned on only with a farm Kubo verified; one left on
  // from before can still be turned off.
  List<Widget> _buildFarmPickup(ListingDraft draft) {
    final verified = _farmVerified;
    final status = _farm?.status;
    return [
      ListingSwitchRow(
        key: const ValueKey('listing-farm-pickup'),
        title: tr('Pickup at the Farm'),
        subtitle: verified
            ? tr('Buyers collect it at your farm. Before a deal they only see your town.')
            : status == FarmStatus.pending
                ? tr('Available once Kubo checks your farm location')
                : tr('Add your farm location and have Kubo check it first'),
        icon: Icons.agriculture_outlined,
        value: draft.allowsFarmPickup,
        enabled: verified || draft.allowsFarmPickup,
        onChanged: (value) => setState(() => draft.allowsFarmPickup = value),
      ),
      if (!verified && status != FarmStatus.pending)
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            key: const ValueKey('listing-farm-location'),
            onPressed: _openFarmLocation,
            icon: const Icon(Icons.add_location_alt_outlined, size: 18),
            label: Text(status == FarmStatus.rejected ? tr('Update Farm Location') : tr('Add Farm Location')),
            style: TextButton.styleFrom(foregroundColor: AppColors.green),
          ),
        ),
    ];
  }

  Widget _buildSubmitBar() {
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.white,
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: SizedBox(
            height: 52,
            child: FilledButton(
              onPressed: _saving ? null : _postCurrent,
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.green,
                disabledBackgroundColor: AppColors.green.withValues(alpha: 0.6),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              child: _saving
                  ? Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.white)),
                        const SizedBox(width: 12),
                        Text(_savingLabel, style: const TextStyle(color: AppColors.white)),
                      ],
                    )
                  // The button's own label style, as on every other main button.
                  : Text(_isEditing ? tr('Save Changes') : tr('List It!')),
            ),
          ),
        ),
      ),
    );
  }
}

/// Market Watch price for the crop being typed, with a one-tap "use it".
class _MarketHint extends StatelessWidget {
  const _MarketHint({required this.reference, required this.marketPrice, required this.onUse});

  final MarketReference reference;
  final double marketPrice;
  final VoidCallback onUse;

  @override
  Widget build(BuildContext context) {
    final price = formatQuantity(double.parse(marketPrice.toStringAsFixed(2)));
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
      decoration: BoxDecoration(
        color: AppColors.green.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          const Icon(Icons.insights_outlined, size: 18, color: AppColors.green),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              tr('Market avg for {name}: PHP {price}/{unit} nationwide' '{source}', {'name': reference.name, 'price': price, 'unit': reference.unit, 'source': isMarketData(reference.source) ? ' (${marketSourceLabel(reference.source)})' : ''}),
              style: const TextStyle(color: AppColors.black, fontSize: 12, height: 1.35),
            ),
          ),
          TextButton(
            onPressed: onUse,
            style: TextButton.styleFrom(foregroundColor: AppColors.green),
            child: Text(tr('Use'), style: TextStyle(fontWeight: FontWeight.w800)),
          ),
        ],
      ),
    );
  }
}
