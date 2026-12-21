import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/utils/amount_input.dart';
import '../../../core/utils/focused_field_scroller.dart';
import '../../../core/utils/offer_price_check.dart';
import '../../../l10n/l10n.dart';
import '../../../shared/data/fulfillment_service.dart';
import '../../../shared/data/market_service.dart';
import '../../../shared/data/negotiation_service.dart';
import '../../listing/widgets/fulfillment_picker.dart';
import '../../listing/widgets/make_offer_dialog.dart' show PriceWarningNote;

/// New terms entered in [showCounterOfferDialog]. [fulfillment] is null when
/// the handover stays as it was.
class CounterOffer {
  const CounterOffer({required this.price, required this.quantity, this.fulfillment});

  final double price;
  final double quantity;
  final OfferFulfillment? fulfillment;
}

/// Edits the terms on the table in reply to [offer]: the price, the
/// quantity, and how the produce changes hands. A seller can move the
/// pickup to a center they reach or take the buyer's farther one and raise
/// the price to cover the trip. Sending it replaces the offer that was on
/// the table, so only one is ever open.
///
/// [bySeller] decides what the handover choices allow: the seller may pick
/// anything, the buyer only what the seller supports. Resolves to null when
/// dismissed; the caller sends the counter and handles the result.
Future<CounterOffer?> showCounterOfferDialog(
  BuildContext context,
  NegotiationRecord offer, {
  required bool bySeller,
}) {
  return showModalBottomSheet<CounterOffer>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: AppColors.white,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
    builder: (_) => _CounterOfferSheet(offer: offer, bySeller: bySeller),
  );
}

class _CounterOfferSheet extends StatefulWidget {
  const _CounterOfferSheet({required this.offer, required this.bySeller});

  final NegotiationRecord offer;
  final bool bySeller;

  @override
  State<_CounterOfferSheet> createState() => _CounterOfferSheetState();
}

class _CounterOfferSheetState extends State<_CounterOfferSheet> {
  late final _priceController = TextEditingController(text: formatAmount(widget.offer.offeredPrice));
  late final _quantityController = TextEditingController(text: formatAmount(widget.offer.offeredQuantity));
  final _fulfillmentService = FulfillmentService();
  // Farm pickup the listing no longer offers (the farm is waiting for a new
  // check) cannot be countered with again, so the choice starts empty and
  // another one has to be picked before the counter is sent.
  late final bool _mustRechoose = widget.offer.fulfillment?.isFarm == true && !widget.offer.farmPickupAvailable;
  late OfferFulfillment? _fulfillment = _mustRechoose ? null : widget.offer.fulfillment;
  SellerFulfillment? _reach;
  String? _error;
  MarketReference? _market;
  final _priceKey = GlobalKey();
  final _quantityKey = GlobalKey();
  final _fulfillmentKey = GlobalKey();

  NegotiationRecord get offer => widget.offer;

  @override
  void initState() {
    super.initState();
    _fulfillmentService.fetchForListing(offer.productId).then((reach) {
      if (mounted) setState(() => _reach = reach);
    }).catchError((Object _) {
      // The picker keeps spinning; price and quantity can still be countered.
    });
    _loadMarket();
  }

  // Only feeds the price warning; a failure leaves that comparison out.
  Future<void> _loadMarket() async {
    final service = MarketService();
    try {
      final market = await service.fetchReference(crop: offer.cropName);
      if (mounted) setState(() => _market = market);
    } catch (_) {
      // Checked against the asking price only.
    } finally {
      service.dispose();
    }
  }

  @override
  void dispose() {
    _priceController.dispose();
    _quantityController.dispose();
    _fulfillmentService.dispose();
    super.dispose();
  }

  // The seller picked a center or courier outside their usual area.
  bool get _farther {
    final reach = _reach;
    final value = _fulfillment;
    if (!widget.bySeller || reach == null || !isCompleteFulfillment(value) || value!.isFarm) return false;
    return value.isPickup ? !reach.supportsCenter('${value.centerId}') : !reach.supportsCourier(value.courierName!);
  }

  /// Set by Send Counter: from then on an empty field is marked too.
  bool _submitted = false;

  // Shown under each field as it is typed.
  String? get _priceError => amountInputError(_priceController.text,
      what: tr('a price per {unit}', {'unit': offer.unit}), maxDecimals: 2, required: _submitted);
  String? get _quantityError => amountInputError(_quantityController.text,
      what: tr('a quantity'), maxDecimals: 3, required: _submitted);

  // Leaving the handover untouched keeps the terms on the table, unless
  // they were farm pickup the listing no longer offers.
  String? get _fulfillmentError {
    final value = _fulfillment;
    return _submitted && (value != null || _mustRechoose) ? fulfillmentError(value) : null;
  }

  // Far from the asking or market price: said, never blocked.
  String? get _priceWarning => _priceError != null
      ? null
      : offerPriceWarning(
          price: double.tryParse(_priceController.text.trim()),
          asking: offer.basePrice,
          market: _market?.comparisonPrice,
          marketUnit: _market?.unit,
          unit: offer.unit,
          askingIsMine: widget.bySeller,
        );

  void _submit() {
    setState(() => _submitted = true);
    // Everything missing is marked at once; scroll to the first of it.
    final firstProblem = _priceError != null
        ? _priceKey
        : _quantityError != null
            ? _quantityKey
            : _fulfillmentError != null
                ? _fulfillmentKey
                : null;
    if (firstProblem != null) {
      ensureFieldVisibleAfterLayout(firstProblem);
      return;
    }
    final price = double.parse(_priceController.text.trim());
    final quantity = double.parse(_quantityController.text.trim());
    final fulfillment = _fulfillment;
    final handoverChanged = fulfillment != null && fulfillment != offer.fulfillment;
    if (price == offer.offeredPrice && quantity == offer.offeredQuantity && !handoverChanged) {
      setState(() => _error = tr('Change the price, quantity or handover, or accept the offer instead.'));
      return;
    }
    Navigator.of(context).pop(CounterOffer(
      price: price,
      quantity: quantity,
      fulfillment: handoverChanged ? fulfillment : null,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final current = [
      'PHP ${formatAmount(offer.offeredPrice)} / ${offer.unit} × ${formatAmount(offer.offeredQuantity)} ${offer.unit}',
      if (offer.fulfillment != null) offer.fulfillment!.label,
    ].join(' · ');

    return Padding(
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
                      tr('Counter on {cropName}', {'cropName': offer.cropName}),
                      style: const TextStyle(color: AppColors.black, fontSize: 18, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 4),
                    Text(tr('On the table: {current}', {'current': current}), style: const TextStyle(color: AppColors.gray, fontSize: 13)),
                    const SizedBox(height: 4),
                    Text(
                      tr('Your counter replaces this offer.'),
                      style: TextStyle(color: AppColors.gray, fontSize: 12),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      key: _priceKey,
                      controller: _priceController,
                      autofocus: true,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      onChanged: (_) => setState(() => _error = null),
                      decoration: InputDecoration(
                        labelText: tr('Price per {unit}', {'unit': offer.unit}),
                        prefixText: 'PHP ',
                        errorText: _priceError,
                      ),
                    ),
                    if (_priceWarning != null) PriceWarningNote(_priceWarning!),
                    const SizedBox(height: 12),
                    TextField(
                      key: _quantityKey,
                      controller: _quantityController,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      onChanged: (_) => setState(() => _error = null),
                      decoration: InputDecoration(
                        labelText: tr('Quantity'),
                        suffixText: offer.unit,
                        errorText: _quantityError,
                      ),
                    ),
                    const SizedBox(height: 20),
                    FulfillmentPicker(
                      key: _fulfillmentKey,
                      reach: _reach,
                      allowsMeetup: offer.allowsMeetup,
                      allowsDelivery: offer.allowsDelivery,
                      allowsFarmPickup: offer.farmPickupAvailable,
                      farmTown: offer.sellerTown,
                      value: _fulfillment,
                      chooser: widget.bySeller ? FulfillmentChooser.seller : FulfillmentChooser.buyer,
                      errorText: _fulfillmentError,
                      onChanged: (value) => setState(() {
                        _fulfillment = value;
                        _error = null;
                      }),
                    ),
                    if (_farther)
                      Container(
                        margin: const EdgeInsets.only(top: 4),
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: Colors.orange.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(Icons.local_gas_station_outlined, size: 16, color: AppColors.black),
                            SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                tr('Farther than you usually go. You can raise the price per unit to cover the extra transport.'),
                                style: TextStyle(color: AppColors.black, fontSize: 12, height: 1.35),
                              ),
                            ),
                          ],
                        ),
                      ),
                    if (_error != null) ...[
                      const SizedBox(height: 12),
                      Text(_error!, style: const TextStyle(color: Colors.redAccent, fontSize: 13)),
                    ],
                  ],
                ),
              ),
            ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => Navigator.of(context).pop(),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.black,
                          side: const BorderSide(color: AppColors.border),
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                        child: Text(tr('Cancel')),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton(
                        onPressed: _submit,
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.green,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                        child: Text(tr('Send Counter'), style: TextStyle(fontWeight: FontWeight.w700)),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Asks the seller why they are declining, from a short list, before the
/// decline goes through, so the buyer knows what to change. Resolves to the
/// picked reason, or null when the seller backs out.
Future<DeclineReason?> showDeclineReasonDialog(BuildContext context) {
  return showModalBottomSheet<DeclineReason>(
    context: context,
    backgroundColor: AppColors.white,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
    builder: (_) => const _DeclineReasonSheet(),
  );
}

class _DeclineReasonSheet extends StatefulWidget {
  const _DeclineReasonSheet();

  @override
  State<_DeclineReasonSheet> createState() => _DeclineReasonSheetState();
}

class _DeclineReasonSheetState extends State<_DeclineReasonSheet> {
  DeclineReason? _reason;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(tr('Decline this offer?'), style: TextStyle(color: AppColors.black, fontSize: 18, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text(
              tr('Pick a reason. The buyer sees it in the chat, so they know what to change.'),
              style: TextStyle(color: AppColors.gray, fontSize: 13),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final reason in DeclineReason.values)
                  ChoiceChip(
                    label: Text(tr(reason.label)),
                    selected: _reason == reason,
                    onSelected: (selected) => setState(() => _reason = selected ? reason : null),
                    showCheckmark: false,
                    labelStyle: TextStyle(
                      color: _reason == reason ? AppColors.green : AppColors.black,
                      fontWeight: _reason == reason ? FontWeight.w700 : FontWeight.w500,
                    ),
                    color: WidgetStateProperty.resolveWith(
                      (states) => states.contains(WidgetState.selected) ? AppColors.green.withValues(alpha: 0.1) : AppColors.white,
                    ),
                    shape: StadiumBorder(side: BorderSide(color: _reason == reason ? AppColors.green : AppColors.border)),
                  ),
              ],
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.black,
                      side: const BorderSide(color: AppColors.border),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                    child: Text(tr('Keep Offer')),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    onPressed: _reason == null ? null : () => Navigator.of(context).pop(_reason),
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.redAccent,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                    child: Text(tr('Decline'), style: TextStyle(fontWeight: FontWeight.w700)),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// `120` for whole numbers, `120.5` otherwise — keeps `kg` labels tidy.
String formatAmount(double value) =>
    value == value.roundToDouble() ? value.toInt().toString() : value.toStringAsFixed(2);
