import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/utils/amount_input.dart';
import '../../../core/utils/focused_field_scroller.dart';
import '../../../core/utils/offer_price_check.dart';
import '../../../l10n/l10n.dart';
import '../../../shared/data/fulfillment_service.dart';
import '../../../shared/data/market_service.dart';
import '../../../shared/data/negotiation_service.dart';
import '../../../shared/data/synthetic_records.dart';
import '../../login/services/auth_service.dart';
import '../../profile/widgets/complete_profile_prompt.dart';
import 'fulfillment_picker.dart';

/// Opens the offer form for [listing] and returns the created negotiation,
/// or null if the user dismissed it or the offer was refused.
///
/// The buyer names a price, a quantity and how the produce changes hands.
/// Only the bagsakan centers and couriers the seller can work with can be
/// picked, so the seller never gets an offer they cannot fulfil.
///
/// [market] is the Market Watch reference the listing page already has; the
/// form looks it up itself when it is not given, for the price warning.
Future<NegotiationRecord?> showMakeOfferDialog(
  BuildContext context,
  SyntheticListingRecord listing, {
  MarketReference? market,
}) {
  final messenger = ScaffoldMessenger.of(context);
  final buyerId = AuthService.currentUserId;

  // These are the cases the server would reject anyway; catching them here
  // keeps the form from opening on something that can never succeed.
  if (buyerId == null) {
    messenger.showSnackBar(SnackBar(content: Text(tr('Log in to make an offer.'))));
    return Future.value(null);
  }
  if (listing.isSoldOut) {
    messenger.showSnackBar(SnackBar(content: Text(tr('This listing is sold out.'))));
    return Future.value(null);
  }
  if (!listing.canReceiveOffers) {
    messenger.showSnackBar(SnackBar(content: Text(tr('This listing cannot receive offers.'))));
    return Future.value(null);
  }
  if (listing.sellerId == buyerId) {
    messenger.showSnackBar(SnackBar(content: Text(tr('This is your own listing.'))));
    return Future.value(null);
  }
  // An account made with Google has no contact number or address yet.
  if (!ensureProfileComplete(context, toDo: tr('make an offer'))) {
    return Future.value(null);
  }

  return showModalBottomSheet<NegotiationRecord>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: AppColors.white,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
    builder: (_) => _MakeOfferSheet(listing: listing, market: market),
  );
}

class _MakeOfferSheet extends StatefulWidget {
  const _MakeOfferSheet({required this.listing, this.market});

  final SyntheticListingRecord listing;
  final MarketReference? market;

  @override
  State<_MakeOfferSheet> createState() => _MakeOfferSheetState();
}

class _MakeOfferSheetState extends State<_MakeOfferSheet> {
  final _priceController = TextEditingController();
  final _quantityController = TextEditingController(text: '1');
  final _service = NegotiationService();
  final _fulfillmentService = FulfillmentService();
  SellerFulfillment? _reach;
  String? _reachError;
  OfferFulfillment? _fulfillment;
  bool _submitting = false;
  String? _error;
  late MarketReference? _market = widget.market;

  // Where each required part sits, so Make Offer can scroll to the first one
  // still missing.
  final _priceKey = GlobalKey();
  final _quantityKey = GlobalKey();
  final _fulfillmentKey = GlobalKey();

  SyntheticListingRecord get listing => widget.listing;
  String get unit => listing.unit ?? tr('unit');

  @override
  void initState() {
    super.initState();
    _loadReach();
    if (_market == null) _loadMarket();
  }

  // Only feeds the price warning, so a failure just leaves that check out.
  Future<void> _loadMarket() async {
    final service = MarketService();
    try {
      final market = await service.fetchReference(
        crop: listing.title,
        region: listing.regionLabel,
        province: listing.provinceLabel,
        city: listing.locationLabel,
      );
      if (mounted) setState(() => _market = market);
    } catch (_) {
      // No market comparison then; the asking price is still checked.
    } finally {
      service.dispose();
    }
  }

  Future<void> _loadReach() async {
    setState(() => _reachError = null);
    try {
      // The listing's own choices, or the seller's profile ones.
      final reach = await _fulfillmentService.fetchForListing(listing.productId!);
      if (mounted) setState(() => _reach = reach);
    } catch (error) {
      if (mounted) setState(() => _reachError = error.toString().replaceFirst('Exception: ', ''));
    }
  }

  @override
  void dispose() {
    _priceController.dispose();
    _quantityController.dispose();
    _service.dispose();
    _fulfillmentService.dispose();
    super.dispose();
  }

  /// Set by Make Offer: from then on an empty field is marked too.
  bool _submitted = false;

  /// Shown under the price field as it is typed: not a number, too many
  /// decimals, zero, or (after Make Offer) empty.
  String? get _priceError => amountInputError(
        _priceController.text,
        what: tr('your price per {unit}', {'unit': unit}),
        maxDecimals: 2,
        required: _submitted,
      );

  /// Shown under the quantity field as it is typed: the same checks, plus
  /// asking for more than the listing has left.
  String? get _quantityError => amountInputError(
        _quantityController.text,
        what: tr('a quantity'),
        maxDecimals: 3,
        required: _submitted,
        max: listing.availableQuantity,
        unit: unit,
      );

  /// The centers and couriers could not be loaded and the choice needs
  /// them: anything but pickup at the farm.
  bool get _reachBlocks => _reachError != null && _fulfillment?.isFarm != true;

  /// Shown under the pickup/delivery choice once Make Offer was pressed
  /// without one. A center or courier that could not be loaded is left to
  /// the load error and its Try Again.
  String? get _fulfillmentError {
    if (!_submitted) return null;
    if (_reachError != null && _fulfillment != null) return null;
    return fulfillmentError(_fulfillment);
  }

  /// Not an error: an offer far from the asking or market price can still be
  /// sent, but the buyer is told first.
  String? get _priceWarning => _priceError != null
      ? null
      : offerPriceWarning(
          price: double.tryParse(_priceController.text.trim()),
          asking: listing.basePrice,
          market: _market?.comparisonPrice,
          marketUnit: _market?.unit,
          unit: unit,
        );

  Future<void> _submit() async {
    setState(() {
      _submitted = true;
      _error = null;
    });
    // Every missing or wrong part is marked at once, in red where it is;
    // the form scrolls to the first so it is not missed below the fold.
    final firstProblem = _priceError != null
        ? _priceKey
        : _quantityError != null
            ? _quantityKey
            : _fulfillmentError != null || _reachBlocks
                ? _fulfillmentKey
                : null;
    if (firstProblem != null) {
      // Every field is built (a Column), so even one below the fold has a
      // place to scroll to once the error text is laid out.
      ensureFieldVisibleAfterLayout(firstProblem);
      return;
    }
    final price = double.parse(_priceController.text.trim());
    final quantity = double.parse(_quantityController.text.trim());
    final fulfillment = _fulfillment;

    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final offer = await _service.createOffer(
        productId: listing.productId!,
        price: price,
        quantity: quantity,
        fulfillment: fulfillment!,
      );
      if (!mounted) return;
      Navigator.of(context).pop(offer);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = error.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  // Why the centers and couriers are missing, with a way to load them again.
  Widget _reachProblem({Key? key}) => Column(
        key: key,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            tr("Could not load the seller's pickup and delivery options. {reachError}", {'reachError': _reachError}),
            style: TextStyle(color: _submitted && _reachBlocks ? Colors.redAccent : AppColors.gray, fontSize: 12),
          ),
          TextButton(onPressed: _loadReach, child: Text(tr('Try Again'))),
        ],
      );

  @override
  Widget build(BuildContext context) {
    final asking = listing.basePrice == null ? listing.price : 'PHP ${_trim(listing.basePrice!)} / $unit';

    return Padding(
      // Lifts the sheet above the keyboard.
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.85,
        minChildSize: 0.5,
        maxChildSize: 0.95,
        builder: (context, scroll) => Column(
          children: [
            const SizedBox(height: 8),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(color: AppColors.border, borderRadius: BorderRadius.circular(2)),
            ),
            Expanded(
              child: SingleChildScrollView(
                controller: scroll,
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      tr('{sellerLabel} listed {title} for {asking}', {'sellerLabel': listing.sellerLabel, 'title': listing.title, 'asking': asking}),
                      style: const TextStyle(color: AppColors.black, fontSize: 16, fontWeight: FontWeight.w700, height: 1.4),
                    ),
                    const SizedBox(height: 8),
                    const Divider(color: AppColors.border, thickness: 1),
                    const SizedBox(height: 12),
                    _Label(tr('Your price per {unit}', {'unit': unit})),
                    const SizedBox(height: 8),
                    _OfferField(
                      key: _priceKey,
                      controller: _priceController,
                      hint: tr('Enter your offer'),
                      suffix: 'PHP',
                      autofocus: true,
                      enabled: !_submitting,
                      errorText: _priceError,
                      onChanged: (_) => setState(() {}),
                    ),
                    if (_priceWarning != null) PriceWarningNote(_priceWarning!),
                    const SizedBox(height: 14),
                    _Label(
                      listing.availableQuantity == null
                          ? tr('Quantity')
                          : tr('Quantity ({availableQuantity} {unit} available)', {'availableQuantity': _trim(listing.availableQuantity!), 'unit': unit}),
                    ),
                    const SizedBox(height: 8),
                    _OfferField(
                      key: _quantityKey,
                      controller: _quantityController,
                      hint: tr('How much'),
                      suffix: unit,
                      enabled: !_submitting,
                      errorText: _quantityError,
                      // Re-checks the format and what is available on every keystroke.
                      onChanged: (_) => setState(() {}),
                    ),
                    const SizedBox(height: 20),
                    // Farm pickup needs no centers or couriers, so a listing
                    // that offers it keeps the picker and shows the load
                    // error where the centers and couriers would be.
                    if (_reachError != null && !listing.farmPickupAvailable)
                      _reachProblem(key: _fulfillmentKey)
                    else
                      FulfillmentPicker(
                        key: _fulfillmentKey,
                        reach: _reach,
                        allowsMeetup: listing.allowsMeetup,
                        allowsDelivery: listing.allowsDelivery,
                        allowsFarmPickup: listing.farmPickupAvailable,
                        farmTown: listing.locationLabel,
                        value: _fulfillment,
                        chooser: FulfillmentChooser.buyer,
                        enabled: !_submitting,
                        errorText: _fulfillmentError,
                        loadProblem: _reachError == null ? null : _reachProblem(),
                        onChanged: (value) => setState(() {
                          _fulfillment = value;
                          _error = null;
                        }),
                      ),
                    if (_error != null) ...[
                      const SizedBox(height: 12),
                      Text(_error!, style: const TextStyle(color: Colors.redAccent, fontSize: 13, height: 1.4)),
                    ],
                  ],
                ),
              ),
            ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
                child: SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: ElevatedButton(
                    onPressed: _submitting ? null : _submit,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.green,
                      foregroundColor: AppColors.white,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    child: _submitting
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.white),
                          )
                        : Text(tr('Make Offer'), style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(color: AppColors.gray, fontSize: 14, fontWeight: FontWeight.w600),
    );
  }
}

/// The amber note under an offer's price when it is far from the asking or
/// market price. Information only: the offer can still be sent.
class PriceWarningNote extends StatelessWidget {
  const PriceWarningNote(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final color = Colors.orange.shade800;
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Semantics(
        liveRegion: true,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.info_outline, size: 16, color: color),
            const SizedBox(width: 6),
            Expanded(
              child: Text(text, style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w600, height: 1.35)),
            ),
          ],
        ),
      ),
    );
  }
}

class _OfferField extends StatelessWidget {
  const _OfferField({
    super.key,
    required this.controller,
    required this.hint,
    required this.suffix,
    required this.enabled,
    this.autofocus = false,
    this.errorText,
    this.onChanged,
  });

  final TextEditingController controller;
  final String hint;
  final String suffix;
  final bool enabled;
  final bool autofocus;

  /// Turns the outline red and is shown under the field when set.
  final String? errorText;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) {
    OutlineInputBorder border(Color color, double width) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: width == 0 ? BorderSide.none : BorderSide(color: color, width: width),
        );

    return TextField(
      controller: controller,
      enabled: enabled,
      autofocus: autofocus,
      onChanged: onChanged,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      style: const TextStyle(color: AppColors.black, fontSize: 18, fontWeight: FontWeight.w500),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(color: AppColors.gray, fontSize: 16),
        suffixText: '$suffix ',
        suffixStyle: const TextStyle(color: AppColors.green, fontSize: 16, fontWeight: FontWeight.w700),
        filled: true,
        fillColor: AppColors.softBackground,
        border: border(AppColors.border, 0),
        enabledBorder: border(AppColors.border, 0),
        focusedBorder: border(AppColors.green, 1.5),
        errorText: errorText,
        errorStyle: const TextStyle(color: Colors.redAccent, fontSize: 13, fontWeight: FontWeight.w600),
        errorBorder: border(Colors.redAccent, 1.5),
        focusedErrorBorder: border(Colors.redAccent, 1.5),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      ),
    );
  }
}

/// Drops a trailing `.0` so quantities read as `30 kg`, not `30.0 kg`.
String _trim(double value) => value == value.roundToDouble() ? value.toInt().toString() : value.toString();
