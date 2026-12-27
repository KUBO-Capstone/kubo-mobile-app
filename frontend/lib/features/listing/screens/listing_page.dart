import 'dart:async';
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../../../l10n/l10n.dart';
import '../providers/listing_page_controller.dart';
import '../widgets/action_button.dart';
import '../widgets/expandable_description.dart';
import '../widgets/listing_image_carousel.dart';
import '../widgets/listing_info_row.dart';
import '../widgets/listing_tag.dart';
import '../widgets/seller_card.dart';
import '../widgets/similar_listings_section.dart';
import '../widgets/make_offer_dialog.dart';
import '../widgets/manage_listing_sheet.dart';
import '../widgets/market_reference_line.dart';
import '../../../core/constants/app_colors.dart';
import '../../../shared/data/listing_options.dart';
import '../../../shared/data/synthetic_records.dart';
import '../../../shared/data/message_service.dart';
import '../../../shared/data/share_service.dart';
import '../../../shared/widgets/kubo_page_route.dart';
import '../../../shared/widgets/kubo_more_menu.dart';
import '../../../shared/widgets/kubo_save_button.dart';
import '../../../shared/widgets/trip_estimate_line.dart';
import '../../chat/screens/chat_page.dart';
import '../../chat/widgets/withdraw_offer_dialog.dart';
import '../../login/services/auth_service.dart';
import '../../orders/screens/order_page.dart';
import '../../report/screens/report_target_page.dart';
import '../../saved/providers/saved_listings_controller.dart';
import '../../shell/providers/app_shell_controller.dart';

/// Detail screen for a single listing item selected from a card grid.
///
/// Pops with `true` when the signed-in seller changed or removed the
/// listing from here, so list screens know to reload.
class ListingPage extends StatefulWidget {
  const ListingPage({super.key, required this.listing});

  static const routeName = '/listing';

  final SyntheticListingRecord listing;

  /// When listing [productId] is the page on screen, refreshes it and returns
  /// true, so a tapped share link does not open it a second time. Not when
  /// something is over it: closing that could lose what was typed there.
  static bool refreshIfOnScreen(int productId) {
    for (final state in _ListingPageState._open) {
      if (state.widget.listing.productId != productId || !(ModalRoute.of(state.context)?.isCurrent ?? false)) continue;
      unawaited(state._controller.refresh());
      return true;
    }
    return false;
  }

  @override
  State<ListingPage> createState() => _ListingPageState();
}

class _ListingPageState extends State<ListingPage> {
  /// The listing pages that are open; see [ListingPage.refreshIfOnScreen].
  static final Set<_ListingPageState> _open = {};

  late final ListingPageController _controller;
  late final StreamSubscription<void> _listingsChanged;
  final ScrollController _scroll = ScrollController();

  /// 0 while the photos fill the top of the screen, 1 once they have
  /// scrolled away: the top bar goes from floating buttons to a solid bar.
  final ValueNotifier<double> _barSolidity = ValueNotifier<double>(0);

  // The bar turns solid over the last stretch of the photos rather than at a
  // single pixel, so it never flickers while the user scrolls slowly there.
  static const double _fadeDistance = 64;

  void _onScroll() {
    final offset = _scroll.hasClients ? _scroll.offset : 0.0;
    final start =
        ListingImageCarousel.height - _ListingTopBar.height - _fadeDistance;
    _barSolidity.value = ((offset - start) / _fadeDistance).clamp(0.0, 1.0);
  }

  @override
  void initState() {
    super.initState();
    _open.add(this);
    _scroll.addListener(_onScroll);
    _controller = ListingPageController(listing: widget.listing);
    _controller.loadMarketReference();
    // The card this opened from may be behind on stock; show what is left now,
    // and again whenever a deal takes stock or gives it back.
    _controller.refresh();
    _listingsChanged = AppShellController.instance.listingsChanged.listen(
      (_) => _controller.refresh(),
    );
  }

  // Seller-only: edit, mark sold out / restore, or remove.
  Future<void> _manage(
    BuildContext context,
    SyntheticListingRecord listing,
  ) async {
    final outcome = await showManageListingSheet(context, listing);
    if (outcome == null || !context.mounted) return;
    if (outcome.removed) {
      _controller.markRemoved();
      Navigator.of(context).pop(true);
      return;
    }
    _controller.replaceListing(outcome.listing!);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          outcome.listing!.isSoldOut
              ? tr('Marked as sold out. Buyers can no longer make offers.')
              : tr('Listing updated.'),
        ),
      ),
    );
  }

  Future<void> _makeOffer(
    BuildContext context,
    SyntheticListingRecord listing,
  ) async {
    final offer = await showMakeOfferDialog(context, listing, market: _controller.marketReference);
    if (offer == null || !context.mounted) return;
    // The offer is the first message of the thread; land the buyer in it.
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ChatPage(conversationId: offer.conversationId),
      ),
    );
    // The offer may have been accepted in there, which takes stock.
    _controller.refresh();
  }

  /// The main button beside Message, from the buyer's thread on this
  /// listing, so it never offers what the server would refuse:
  /// - Make Offer when nothing is open there (or there is no thread yet).
  /// - Withdraw Offer while their offer waits on the seller; View Offer
  ///   instead once their withdrawals on this listing are used up.
  /// - View Counter when the seller has countered and it is their move.
  /// - Arrange Pickup for an accepted deal that still needs its handover.
  /// - View Order while their order is not yet received or cancelled: one
  ///   deal per listing at a time, so no new offer until then.
  /// View Offer, View Counter and Arrange Pickup open the chat, where the
  /// offer card has every option; View Order opens the order.
  Widget _offerButton(
    BuildContext context,
    SyntheticListingRecord listing, {
    required bool profileIncomplete,
  }) {
    return _dealButton(context) ??
        ActionButton(
          label: tr('Make Offer'),
          color: AppColors.green,
          textColor: AppColors.white,
          dimmed: profileIncomplete,
          onPressed: () => _makeOffer(context, listing),
        );
  }

  /// The button for what the buyer already has going on this listing (every
  /// case of [_offerButton] but Make Offer), or null when there is nothing.
  /// Shown on a sold-out listing too: the deal that took the last of the
  /// stock still needs its pickup and its order.
  Widget? _dealButton(BuildContext context) {
    final thread = _controller.thread;
    final userId = AuthService.currentUserId;
    if (thread != null && userId != null) {
      if (thread.hasOpenOffer && !thread.isOfferTurnOf(userId)) {
        final left = thread.withdrawalsLeft;
        if (left == null || left > 0) {
          return ActionButton(
            label: tr('Withdraw Offer'),
            color: Colors.redAccent,
            textColor: Colors.redAccent,
            outlined: true,
            onPressed:
                _controller.isOfferBusy
                    ? null
                    : () => _withdrawOffer(context, thread, userId),
          );
        }
        return _openThreadButton(context, tr('View Offer'), thread);
      }
      if (thread.hasOpenOffer) {
        return _openThreadButton(context, tr('View Counter'), thread);
      }
      if (thread.canPlaceOrder(userId)) {
        return _openThreadButton(context, tr('Arrange Pickup'), thread);
      }
      final orderId = thread.orderId;
      if (orderId != null && thread.hasOpenOrder) {
        return ActionButton(
          label: tr('View Order'),
          color: AppColors.green,
          textColor: AppColors.white,
          onPressed: () => _openOrder(context, orderId),
        );
      }
    }
    return null;
  }

  Widget _openThreadButton(
    BuildContext context,
    String label,
    ConversationRecord thread,
  ) {
    return ActionButton(
      label: label,
      color: AppColors.green,
      textColor: AppColors.white,
      onPressed: () => _openThread(context, thread.id),
    );
  }

  Future<void> _openThread(BuildContext context, int conversationId) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ChatPage(conversationId: conversationId),
      ),
    );
    // Whatever was done in there (accepted, countered, withdrawn) shows here.
    _controller.refresh();
  }

  Future<void> _openOrder(BuildContext context, int orderId) async {
    await Navigator.of(context).push<bool>(
      KuboPageRoute<bool>(builder: (_) => OrderPage(orderId: orderId)),
    );
    // Received or cancelled in there: Make Offer comes back.
    _controller.refresh();
  }

  Future<void> _withdrawOffer(
    BuildContext context,
    ConversationRecord thread,
    int userId,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    // The offer the dialog describes; the server refuses if another has
    // taken its place by the time it is confirmed.
    final offerId = thread.activeOfferId;
    if (!await confirmWithdrawOffer(context, thread, userId)) return;
    final error = await _controller.withdrawOffer(offerId: offerId);
    messenger.showSnackBar(
      SnackBar(content: Text(error ?? tr('Offer withdrawn.'))),
    );
  }

  // Opens (or creates) the buyer's thread on this listing without an offer.
  Future<void> _message(
    BuildContext context,
    SyntheticListingRecord listing,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final buyerId = AuthService.currentUserId;
    final productId = listing.productId;
    if (buyerId == null) {
      messenger.showSnackBar(
        SnackBar(content: Text(tr('Log in to message the seller.'))),
      );
      return;
    }
    if (productId == null) {
      messenger.showSnackBar(
        SnackBar(content: Text(tr('This listing cannot be messaged.'))),
      );
      return;
    }
    final service = MessageService();
    try {
      final thread = await service.openConversation(productId: productId);
      if (!context.mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => ChatPage(conversationId: thread.id),
        ),
      );
      _controller.refresh();
    } catch (error) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(error.toString().replaceFirst('Exception: ', '')),
        ),
      );
    } finally {
      service.dispose();
    }
  }

  /// Share, and Report for anyone but the seller. Empty for a mock row,
  /// which has nothing to link to or report.
  List<KuboMenuAction> _menuActions(
    BuildContext context,
    SyntheticListingRecord listing, {
    required bool isOwner,
  }) {
    if (listing.productId == null) return const [];
    return [
      KuboMenuAction(
        icon: Icons.share_outlined,
        label: tr('Share'),
        onSelected: () => _share(listing),
      ),
      if (!isOwner)
        KuboMenuAction(
          icon: Icons.flag_outlined,
          label: tr('Report This Listing'),
          isWarning: true,
          onSelected:
              () => ReportTargetPage.open(
                context,
                ReportTargetPage.listing(listing: listing),
              ),
        ),
    ];
  }

  /// The listing's share link, once the server has given it.
  Uri? _shareLink;
  bool _gettingShareLink = false;

  // The link is https://<server>/s/<code>, with a random code: it shows a
  // preview card in chats and opens the app on a phone that has it.
  Future<void> _share(SyntheticListingRecord listing) async {
    final productId = listing.productId;
    if (productId == null || _gettingShareLink) return;
    final messenger = ScaffoldMessenger.of(context);
    var link = _shareLink;
    if (link == null) {
      _gettingShareLink = true;
      final service = ShareService();
      try {
        link = _shareLink = await service.linkTo(ShareTargetType.listing, productId);
      } catch (error) {
        messenger.showSnackBar(
          SnackBar(content: Text(tr('Could not make a share link. {reason}', {'reason': error.toString().replaceFirst('Exception: ', '')}))),
        );
        return;
      } finally {
        _gettingShareLink = false;
        service.dispose();
      }
    }
    if (!mounted) return;
    final where =
        listing.locationLabel.isEmpty ? '' : tr(' in {locationLabel}', {'locationLabel': listing.locationLabel});
    await Share.share(
      tr('{title}, {price}{where}.\n\n' 'See it on Kubo: {link}', {'title': listing.title, 'price': listing.price, 'where': where, 'link': link}),
      subject: tr('{title} on Kubo', {'title': listing.title}),
    );
  }

  @override
  void dispose() {
    _open.remove(this);
    _listingsChanged.cancel();
    _scroll.dispose();
    _barSolidity.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      // The carousel heart reads the app-wide saved set, so a toggle here or
      // on any card behind this page repaints it.
      animation: Listenable.merge([
        _controller,
        SavedListingsController.instance,
      ]),
      builder: (_, __) {
        final listing = _controller.listing;
        final isOwner = listing.isOwnedBy(AuthService.currentUserId);
        final canSave = KuboSaveButton.canSave(listing);

        // Every kind of back goes through (the button, Android back, the iOS
        // swipe from the left edge) and hands back whether anything changed.
        return KuboResultOnPop<bool>(
          result: () => _controller.changed,
          child: Scaffold(
            backgroundColor: AppColors.white,
            body: SafeArea(
              // The top bar sits over the scrolling page and stays put, so
              // Back and the menu are always one tap away however far down
              // the details the user has read.
              child: Stack(
                children: [
                  SingleChildScrollView(
                    controller: _scroll,
                    padding: const EdgeInsets.only(bottom: 28),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ListingImageCarousel(
                          images: _controller.images,
                          isFavorite: SavedListingsController.instance.isSaved(
                            listing.productId,
                          ),
                          onBackPressed:
                              () => Navigator.of(
                                context,
                              ).pop(_controller.changed),
                          onFavoriteToggle:
                              canSave
                                  ? () =>
                                      KuboSaveButton.toggle(context, listing)
                                  : null,
                          showControls: false,
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          listing.price,
                                          style: const TextStyle(
                                            color: AppColors.green,
                                            fontSize: 24,
                                            fontWeight: FontWeight.w800,
                                            height: 1.2,
                                          ),
                                        ),
                                        // The buyer's overprice check: how the
                                        // asking price sits against Market Watch.
                                        MarketReferenceLine(
                                          reference:
                                              _controller.marketReference,
                                          askingPrice: listing.basePrice,
                                          unit: listing.unit,
                                        ),
                                        const SizedBox(height: 8),
                                        Text(
                                          listing.title,
                                          style: const TextStyle(
                                            color: AppColors.black,
                                            fontSize: 18,
                                            fontWeight: FontWeight.w800,
                                            height: 1.2,
                                          ),
                                        ),
                                        const SizedBox(height: 18),
                                        Wrap(
                                          spacing: 10,
                                          runSpacing: 10,
                                          children: [
                                            if (listing.isSoldOut)
                                              ListingTag(
                                                label: tr('Sold Out'),
                                              ),
                                            if (listing.isPreorder)
                                              ListingTag(
                                                label: tr('Pre-order'),
                                              ),
                                            if (listing.qualityGrade != null)
                                              ListingTag(
                                                label: tr(ListingOptions.labelOf(
                                                  ListingOptions.qualityGrades,
                                                  listing.qualityGrade,
                                                )),
                                              ),
                                            if (listing.farmingMethod != null &&
                                                listing.farmingMethod !=
                                                    'conventional')
                                              ListingTag(
                                                label: tr(ListingOptions.labelOf(
                                                  ListingOptions.farmingMethods,
                                                  listing.farmingMethod,
                                                )),
                                              ),
                                            ListingTag(
                                              label: listing.regionLabel,
                                            ),
                                            ...listing.groups
                                                .take(2)
                                                .map(
                                                  (groupName) => ListingTag(
                                                    label:
                                                        tr(ListingOptions.labelOf(
                                                          ListingOptions
                                                              .categories,
                                                          groupName,
                                                        )),
                                                  ),
                                                ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 18),
                              Column(
                                children: [
                                  ListingInfoRow(
                                    icon: Icons.location_on_outlined,
                                    value: listing.locationLabel,
                                  ),
                                  const SizedBox(height: 8),
                                  if (!isOwner && listing.tripEstimate != null) ...[
                                    TripEstimateLine(estimate: listing.tripEstimate, otherParty: tr('you')),
                                    const SizedBox(height: 8),
                                  ],
                                  if (listing.availableQuantity != null) ...[
                                    ListingInfoRow(
                                      icon: Icons.inventory_2_outlined,
                                      value:
                                          tr('{availableQuantity} {unit} available', {'availableQuantity': formatQuantity(listing.availableQuantity!), 'unit': listing.unit ?? ''}),
                                    ),
                                    const SizedBox(height: 8),
                                  ],
                                  if (listing.harvestDate != null) ...[
                                    ListingInfoRow(
                                      icon: Icons.agriculture_outlined,
                                      value:
                                          listing.isPreorder
                                              ? tr('Expected harvest {harvestDate}', {'harvestDate': formatListingDate(listing.harvestDate!)})
                                              : tr('Harvested {harvestDate}', {'harvestDate': formatListingDate(listing.harvestDate!)}),
                                    ),
                                    const SizedBox(height: 8),
                                  ],
                                  Builder(
                                    builder: (_) {
                                      final likes = listing.likesWith(
                                        savedNow: SavedListingsController.instance.isSaved(listing.productId),
                                      );
                                      return ListingInfoRow(
                                        icon: Icons.favorite_border,
                                        value: '$likes ${likes == 1 ? tr('like') : tr('likes')}',
                                      );
                                    },
                                  ),
                                  const SizedBox(height: 8),
                                  ListingInfoRow(
                                    icon: Icons.calendar_today_outlined,
                                    value: listing.date,
                                  ),
                                ],
                              ),
                              const SizedBox(height: 24),
                              Text(
                                tr('About This Listing'),
                                style: TextStyle(
                                  color: AppColors.black,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 10),
                              ExpandableDescription(text: listing.description),
                              if (listing.productId != null) ...[
                                const SizedBox(height: 24),
                                Text(
                                  tr('Deal Method'),
                                  style: TextStyle(
                                    color: AppColors.black,
                                    fontSize: 16,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(height: 10),
                                if (listing.allowsMeetup)
                                  _DealMethodRow(
                                    icon: Icons.warehouse_outlined,
                                    title: tr('Meet-up'),
                                    subtitle: tr('Pick it up at a bagsakan center'),
                                  ),
                                if (listing.allowsDelivery)
                                  _DealMethodRow(
                                    icon: Icons.local_shipping_outlined,
                                    title: tr('Delivery'),
                                    subtitle: tr('The farmer ships it by courier'),
                                  ),
                                // Buyers only see the town until a deal is
                                // made; the order then has the farm's place.
                                if (listing.farmPickupAvailable)
                                  _DealMethodRow(
                                    icon: Icons.agriculture_outlined,
                                    title: tr('Pickup at the Farm'),
                                    subtitle: tr('Pick it up at the farm near {town}. The exact place is shared once the deal is made.', {'town': listing.locationLabel}),
                                  )
                                else if (isOwner && listing.allowsFarmPickup)
                                  _DealMethodRow(
                                    icon: Icons.agriculture_outlined,
                                    title: tr('Pickup at the Farm'),
                                    subtitle: tr('Buyers will see this once Kubo checks your farm location.'),
                                  ),
                              ],
                              const SizedBox(height: 24),
                              SellerCard(listing: listing),
                              const SizedBox(height: 28),
                            ],
                          ),
                        ),
                        // Buyers comparing; a seller looking at their own listing
                        // is not shopping for more of it.
                        if (listing.productId != null && !isOwner)
                          SimilarListingsSection(productId: listing.productId!, cropName: listing.title),
                      ],
                    ),
                  ),
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    child: ValueListenableBuilder<double>(
                      valueListenable: _barSolidity,
                      builder:
                          (context, solidity, _) => _ListingTopBar(
                            solidity: solidity,
                            title: listing.title,
                            onBack:
                                () => Navigator.of(
                                  context,
                                ).pop(_controller.changed),
                            menuActions: _menuActions(
                              context,
                              listing,
                              isOwner: isOwner,
                            ),
                            isSaved: SavedListingsController.instance.isSaved(
                              listing.productId,
                            ),
                            onSave:
                                canSave
                                    ? () =>
                                        KuboSaveButton.toggle(context, listing)
                                    : null,
                          ),
                    ),
                  ),
                ],
              ),
            ),
            bottomNavigationBar: SafeArea(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 12,
                ),
                child:
                    isOwner
                        // The seller has nothing to message or offer on; give
                        // them the manage actions instead.
                        ? ActionButton(
                          label: tr('Manage Listing'),
                          color: AppColors.green,
                          textColor: AppColors.white,
                          onPressed: () => _manage(context, listing),
                        )
                        // Nothing left to ask about or offer on, unless the
                        // buyer has a deal here (_dealButton).
                        : listing.isSoldOut && _dealButton(context) == null
                        ? SizedBox(
                          width: double.infinity,
                          child: ActionButton(
                            label: tr('Sold'),
                            color: AppColors.green,
                            textColor: AppColors.white,
                            onPressed: null,
                          ),
                        )
                        : ValueListenableBuilder<Map<String, dynamic>?>(
                          // Greys out the moment the profile is finished.
                          valueListenable: AuthService.currentUserListenable,
                          builder: (context, _, __) {
                            // Still tappable: the tap says what is missing.
                            final profileIncomplete =
                                AuthService.missingProfileDetails.isNotEmpty;
                            return Row(
                              children: [
                                Expanded(
                                  // Secondary: outlined, so Make Offer leads.
                                  child: ActionButton(
                                    label: tr('Message'),
                                    color: AppColors.green,
                                    textColor: AppColors.green,
                                    outlined: true,
                                    onPressed: () => _message(context, listing),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: _offerButton(
                                    context,
                                    listing,
                                    profileIncomplete: profileIncomplete,
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Back, Save and the kebab menu (Share, Report), kept at the top of the
/// listing page while it scrolls. Over the photos they float as round white
/// buttons; once the photos have scrolled away the bar fills in behind them
/// (frosted, with a hairline under it) and the listing's title fades in, so
/// the buttons stay readable over text and cards.
class _ListingTopBar extends StatelessWidget {
  const _ListingTopBar({
    required this.solidity,
    required this.title,
    required this.onBack,
    required this.isSaved,
    this.menuActions = const [],
    this.onSave,
  });

  static const double height = 60;

  /// The round buttons' size, and the gap above them that keeps them off
  /// the very top of the screen.
  static const double buttonSize = 40;
  static const double buttonIconSize = 20;
  static const double topGap = 6;

  /// 0 over the photos, 1 once they are gone.
  final double solidity;
  final String title;
  final VoidCallback onBack;

  /// What the kebab menu offers; no kebab when empty.
  final List<KuboMenuAction> menuActions;
  final bool isSaved;
  final VoidCallback? onSave;

  @override
  Widget build(BuildContext context) {
    final buttons = <Widget>[
      if (onSave != null)
        _TopBarButton(
          icon: isSaved ? Icons.favorite : Icons.favorite_border,
          color: isSaved ? AppColors.green : AppColors.black,
          tooltip: isSaved ? tr('Remove from saved') : tr('Save listing'),
          solidity: solidity,
          onPressed: onSave!,
        ),
      if (onSave != null && menuActions.isNotEmpty) const SizedBox(width: 8),
      if (menuActions.isNotEmpty)
        KuboMoreMenu(
          actions: menuActions,
          // Fades with the other buttons as the bar turns solid.
          background: AppColors.white.withValues(alpha: 0.9 * (1 - solidity)),
          elevation: 2 * (1 - solidity),
          size: 46,
          iconSize: buttonIconSize,
        ),
    ];
    final bar = Container(
      height: height,
      padding: const EdgeInsets.fromLTRB(12, topGap, 12, 0),
      decoration: BoxDecoration(
        color: AppColors.white.withValues(alpha: 0.92 * solidity),
        border: Border(
          bottom: BorderSide(
            color: AppColors.border.withValues(alpha: solidity),
            width: 1,
          ),
        ),
      ),
      child: Row(
        children: [
          _TopBarButton(
            icon: Icons.arrow_back,
            tooltip: tr('Back'),
            solidity: solidity,
            onPressed: onBack,
          ),
          const SizedBox(width: 12),
          // Only there once the heading has scrolled away under it, and
          // hidden from screen readers, which read the page's own heading.
          Expanded(
            child:
                solidity == 0
                    ? const SizedBox.shrink()
                    : ExcludeSemantics(
                      child: Opacity(
                        opacity: solidity,
                        child: Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppColors.black,
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
          ),
          const SizedBox(width: 12),
          ...buttons,
        ],
      ),
    );
    if (solidity == 0) return bar;
    // Frosts whatever scrolls under the bar once it has a background.
    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 12 * solidity, sigmaY: 12 * solidity),
        child: bar,
      ),
    );
  }
}

/// A top bar button: a white disc over the photos that melts into the bar
/// as it turns solid, while the icon stays the same size and colour.
class _TopBarButton extends StatelessWidget {
  const _TopBarButton({
    required this.icon,
    required this.tooltip,
    required this.solidity,
    required this.onPressed,
    this.color = AppColors.black,
  });

  final IconData icon;
  final String tooltip;
  final double solidity;
  final VoidCallback onPressed;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.white.withValues(alpha: 0.9 * (1 - solidity)),
      shape: const CircleBorder(),
      elevation: 2 * (1 - solidity),
      shadowColor: Colors.black26,
      child: IconButton(
        icon: Icon(icon, color: color),
        iconSize: _ListingTopBar.buttonIconSize,
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints.tightFor(
          width: _ListingTopBar.buttonSize,
          height: _ListingTopBar.buttonSize,
        ),
        tooltip: tooltip,
        onPressed: onPressed,
      ),
    );
  }
}

class _DealMethodRow extends StatelessWidget {
  const _DealMethodRow({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Icon(icon, color: AppColors.green, size: 24),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: AppColors.black,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  subtitle,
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
