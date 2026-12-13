import 'dart:async';

import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/constants/app_assets.dart';
import '../../../core/constants/app_colors.dart';
import '../../../shared/widgets/kubo_back_button.dart';
import '../../../shared/widgets/kubo_page_route.dart';
import '../../../shared/widgets/kubo_bottom_navigation_bar.dart';
import '../../../shared/widgets/kubo_listing_card.dart';
import '../../../shared/widgets/kubo_more_menu.dart';
import '../../report/screens/report_target_page.dart';
import '../../../shared/data/message_service.dart';
import '../../chat/screens/chat_page.dart';
import '../../shell/providers/app_shell_controller.dart';
import '../../../shared/data/synthetic_records.dart';
import '../widgets/message_listing_picker.dart';
import '../../listing/widgets/manage_listing_sheet.dart';
import '../../login/widgets/log_out_flow.dart';
import '../../login/services/auth_service.dart';
import '../../orders/providers/orders_controller.dart';
import '../../orders/screens/order_page.dart';
import '../../orders/widgets/order_card.dart';
import '../../saved/providers/saved_listings_controller.dart';
import '../providers/profile_page_controller.dart';
import '../../../core/utils/formatters.dart';
import '../../earnings/screens/lifetime_earnings_page.dart';
import '../../reviews/widgets/rating_summary_card.dart';
import '../../reviews/widgets/review_card.dart';
import '../widgets/profile_empty_state.dart';
import '../widgets/profile_header_card.dart';
import '../widgets/profile_section_tab_bar.dart';
import '../../../shared/data/profile_service.dart';
import '../../../shared/widgets/kubo_hide_on_scroll.dart';
import 'edit_profile_page.dart';
import 'account_settings_page.dart';
import 'follow_list_page.dart';

/// The Orders tab's filter: every order, the ones the user bought, or the
/// ones they sold.
enum OrderSideFilter { all, bought, sold }

/// Profile tab that renders the own-account or visitor profile experience.
class ProfilePage extends StatefulWidget {
  const ProfilePage({
    super.key,
    this.initialLocationLabel = 'Caybiga',
    this.isOwnProfile = true,
    this.subject,
    this.isTabRoot = false,
  });

  /// Opens the profile behind a listing's seller box. Falls back to the own
  /// profile when the viewer is looking at their own listing.
  factory ProfilePage.forSeller({
    required int sellerId,
    required String sellerName,
    String? locationLabel,
  }) {
    if (sellerId == AuthService.currentUserId) {
      return const ProfilePage();
    }
    return ProfilePage(
      isOwnProfile: false,
      subject: ProfileSubject(
        userId: sellerId,
        displayName: sellerName,
        locationLabel: locationLabel,
      ),
    );
  }

  /// Route name used by the app shell when opening the profile tab.
  static const routeName = '/profile';

  /// Current account location carried from onboarding and the home tab.
  final String initialLocationLabel;

  /// Whether this page should render as the signed-in user's own account.
  final bool isOwnProfile;

  /// Account to show when [isOwnProfile] is false.
  final ProfileSubject? subject;

  /// The Profile tab itself, under the shell's bar. Every other profile (a
  /// seller's, or your own reached from one of your listings) is pushed
  /// above the shell, gets a back button, and draws the bar itself.
  final bool isTabRoot;

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  late final ProfilePageController _controller;

  // Own profile only: purchases and sales for the Orders tab.
  final OrdersController _orders = OrdersController();

  final ScrollController _scroll = ScrollController();
  final GlobalKey<RefreshIndicatorState> _refreshKey = GlobalKey<RefreshIndicatorState>();

  /// The section tab row, scrolled to by the header's Listings number.
  final GlobalKey _sectionTabsKey = GlobalKey();

  /// Which side of the deal the Orders tab shows.
  OrderSideFilter _orderFilter = OrderSideFilter.all;
  StreamSubscription<AppTab>? _reselected;
  late final StreamSubscription<void> _listingsChanged;
  bool _wasActiveTab = true;

  @override
  void initState() {
    super.initState();
    _listenToShell();
    // A deal takes stock off a listing (or a cancelled one gives it back),
    // and a listing with nothing left reads sold out: keep the grid current.
    _listingsChanged = AppShellController.instance.listingsChanged.listen((_) => _controller.loadListings());
    _controller = ProfilePageController(
      isOwnProfile: widget.isOwnProfile,
      subject: widget.subject,
    );
    _controller.loadListings();
    _controller.loadProfile();
    _controller.loadReviews();
    if (widget.isOwnProfile) {
      SavedListingsController.instance.load();
      _orders.load();
      _controller.loadEarnings();
      AuthService.currentUserListenable.addListener(_handleCurrentUserChanged);
    }
  }

  // Own profile: contact details saved from somewhere else (Edit Profile
  // opened by the "complete your profile" banner) reload this page's copy.
  // A reload stores the same values back, so it cannot set itself off again.
  void _handleCurrentUserChanged() {
    final loaded = _controller.loadedProfile;
    final user = AuthService.currentUser;
    if (loaded == null || user == null) return;
    if (loaded['contact_number'] != user['contact_number'] ||
        loaded['preferred_address_id'] != user['preferred_address_id']) {
      _controller.loadProfile();
    }
  }

  Future<void> _openEarnings() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const LifetimeEarningsPage()),
    );
    if (!mounted) return;
    // A listing may have been posted from the earnings page.
    _controller.loadEarnings();
    _controller.loadListings();
  }

  @override
  void dispose() {
    _reselected?.cancel();
    _listingsChanged.cancel();
    if (widget.isOwnProfile) AuthService.currentUserListenable.removeListener(_handleCurrentUserChanged);
    if (widget.isTabRoot) AppShellController.instance.removeListener(_handleShellTabChanged);
    _scroll.dispose();
    _controller.dispose();
    _orders.dispose();
    super.dispose();
  }

  void _listenToShell() {
    if (!widget.isTabRoot) return;
    // Tapping Profile again scrolls back to the top, then refreshes.
    _reselected = AppShellController.instance.onReselect(
      AppTab.profile,
      () => scrollToTopOr(_scroll, () => _refreshKey.currentState?.show()),
    );
    AppShellController.instance.addListener(_handleShellTabChanged);
  }

  // Coming back to the Profile tab picks up listings posted and orders
  // placed since it was last open, the way a social app's profile does.
  void _handleShellTabChanged() {
    final isActive = AppShellController.instance.current == AppTab.profile;
    if (isActive && !_wasActiveTab) {
      _controller.loadProfile();
      _controller.loadListings();
      if (widget.isOwnProfile) _orders.load();
    }
    _wasActiveTab = isActive;
  }

  Future<void> _refresh() async {
    await Future.wait<void>([
      _controller.loadProfile(),
      _controller.loadListings(),
      if (widget.isOwnProfile) SavedListingsController.instance.load(),
      if (widget.isOwnProfile) _orders.load(),
    ]);
  }

  Future<void> _openOrder(int orderId) async {
    final changed = await Navigator.of(context).push<bool>(
      KuboPageRoute<bool>(builder: (_) => OrderPage(orderId: orderId)),
    );
    if (!mounted) return;
    // A cancelled order puts stock back on a listing, so reload both.
    if (changed == true) {
      _orders.load();
      _controller.loadListings();
    }
  }

  Future<void> _openCreateListing() async {
    final created = await AppShellController.instance.createListing(context);
    if (created != null && mounted) {
      _controller.loadListings();
    }
  }

  // Seller actions on one of their own cards: edit, sold out, remove.
  Future<void> _manageListing(SyntheticListingRecord listing) async {
    final outcome = await showManageListingSheet(context, listing);
    if (outcome == null || !mounted) return;
    _controller.applyOutcome(listing.id, updated: outcome.listing);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          outcome.removed
              ? 'Listing removed.'
              : outcome.listing!.isSoldOut
                  ? 'Marked as sold out.'
                  : 'Listing updated.',
        ),
      ),
    );
    _controller.loadListings();
    AppShellController.instance.notifyListingsChanged();
  }

  Future<void> _openEditProfile() async {
    final user = AuthService.currentUser;
    if (user == null) return;
    final updated = await Navigator.of(context).push<Map<String, dynamic>>(
      MaterialPageRoute<Map<String, dynamic>>(builder: (_) => EditProfilePage(user: user)),
    );
    if (updated != null && mounted) await _controller.setProfile(updated);
  }

  /// The account this page shows: yours, or the seller's.
  int? get _profileUserId => widget.isOwnProfile ? AuthService.currentUserId : widget.subject?.userId;

  Future<void> _openShare() async {
    final profile = _controller.profile;
    final userId = _profileUserId;
    if (userId == null) return;
    final shareText = [
      '${profile.displayName} on Kubo',
      if (profile.about.isNotEmpty) profile.about,
      'View this profile: https://kubo.app/profile/$userId',
    ].join('\n\n');
    await Share.share(shareText, subject: '${profile.displayName} on Kubo');
  }

  /// The kebab menu at the top right: Share, and Report on anyone else's
  /// profile.
  List<KuboMenuAction> get _menuActions {
    final userId = _profileUserId;
    if (userId == null) return const [];
    return [
      KuboMenuAction(icon: Icons.share_outlined, label: 'Share', onSelected: _openShare),
      if (!widget.isOwnProfile)
        KuboMenuAction(
          icon: Icons.flag_outlined,
          label: 'Report This Profile',
          isWarning: true,
          onSelected: () => ReportTargetPage.open(
            context,
            ReportTargetPage.profile(userId: userId, profile: _controller.profile),
          ),
        ),
    ];
  }

  Future<void> _openSettings() async {
    final user = AuthService.currentUser;
    if (user == null) return;
    final updated = await Navigator.of(context).push<Map<String, dynamic>>(
      KuboPageRoute<Map<String, dynamic>>(
        builder: (_) => AccountSettingsPage(user: user, onLogout: _logout),
      ),
    );
    if (updated != null && mounted) await _controller.setProfile(updated);
  }

  // Follows, or unfollows when already following. The button and the count
  // have already changed by the time this returns; only a refusal is shown.
  Future<void> _followProfile() async {
    final messenger = ScaffoldMessenger.of(context);
    final error = await _controller.toggleFollow();
    if (error != null) messenger.showSnackBar(SnackBar(content: Text(error)));
  }

  // The Following and Followers numbers open their lists. Your own lists
  // always open; someone else's only while they have not hidden them in
  // Privacy settings (the server checks too, for a profile loaded before
  // the change).
  Future<void> _openFollowList(FollowListKind kind) async {
    final userId = _profileUserId;
    if (userId == null) return;
    final profile = _controller.profile;
    if (!_controller.isViewingOwnAccount && profile.hidesFollowLists) {
      await _showUnavailable(
        title: 'List not available',
        message: '${profile.displayName} turned off their ${kind.name} list.',
      );
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => FollowListPage(
          userId: userId,
          displayName: profile.displayName,
          initialKind: kind,
          followersCount: profile.followersCount,
          followingCount: profile.followingCount,
        ),
      ),
    );
    // Follows and unfollows made from the list change the counts.
    if (mounted) _controller.loadProfile();
  }

  // The Listings number jumps to the Listings tab and scrolls it into view.
  void _showListings() {
    if (!widget.isOwnProfile && _controller.profile.isPrivate) {
      _showUnavailable(
        title: 'Listings not available',
        message: 'This profile is private. Their listings still show in search and on the map.',
      );
      return;
    }
    _controller.selectSection(ProfileSection.listings);
    final tabs = _sectionTabsKey.currentContext;
    if (tabs == null) return;
    Scrollable.ensureVisible(
      tabs,
      duration: const Duration(milliseconds: 380),
      curve: Curves.easeOutCubic,
    );
  }

  Future<void> _showUnavailable({required String title, required String message}) {
    return showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.white,
        icon: const Icon(Icons.lock_outline, color: AppColors.gray),
        title: Text(title),
        content: Text(message, textAlign: TextAlign.center),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            style: TextButton.styleFrom(foregroundColor: AppColors.green),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  // Chats belong to a listing, so messaging a seller means asking about one
  // of theirs: pick it (skipped when there is only one), then open the same
  // thread the listing page's Message button opens.
  Future<void> _messageProfile() async {
    final messenger = ScaffoldMessenger.of(context);
    final name = _controller.profile.displayName;
    if (AuthService.currentUserId == null) {
      messenger.showSnackBar(const SnackBar(content: Text('Log in to message sellers.')));
      return;
    }
    if (_controller.listings.isEmpty) await _controller.loadListings();
    if (!mounted) return;
    final listings = _controller.listings
        .where((listing) => listing.productId != null && !listing.isSoldOut)
        .toList(growable: false);
    if (listings.isEmpty) {
      messenger.showSnackBar(SnackBar(content: Text('$name has no listings to ask about yet.')));
      return;
    }
    final listing = listings.length == 1
        ? listings.first
        : await showMessageListingPicker(context, sellerName: name, listings: listings);
    if (listing == null || !mounted) return;
    final service = MessageService();
    try {
      final thread = await service.openConversation(productId: listing.productId!);
      if (!mounted) return;
      Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => ChatPage(conversationId: thread.id)),
      );
    } catch (error) {
      messenger.showSnackBar(
        SnackBar(content: Text(error.toString().replaceFirst('Exception: ', ''))),
      );
    } finally {
      service.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final page = Scaffold(
      backgroundColor: AppColors.white,
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(key: _refreshKey, color: AppColors.green, onRefresh: _refresh, child: AnimatedBuilder(
          animation: Listenable.merge([_controller, SavedListingsController.instance, _orders]),
          builder: (context, _) {
            return CustomScrollView(
              controller: _scroll,
              // Pull-to-refresh has to work even when the profile is short.
              physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
              slivers: [
                SliverToBoxAdapter(
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      SizedBox(
                        height: 178,
                        width: double.infinity,
                        child: Image.asset(
                          AppAssets.coverLandscape,
                          fit: BoxFit.cover,
                        ),
                      ),
                      // Every profile pushed above the shell (a seller's, or
                      // your own from one of your listings) needs a way back;
                      // the Profile tab itself never does.
                      if (!widget.isTabRoot && Navigator.of(context).canPop())
                        Positioned(
                          top: 8,
                          left: 8,
                          child: Material(
                            color: AppColors.white,
                            shape: const CircleBorder(),
                            elevation: 2,
                            child: const KuboBackButton(),
                          ),
                        ),
                      if (_menuActions.isNotEmpty)
                        Positioned(
                          top: 8,
                          right: 8,
                          child: KuboMoreMenu(actions: _menuActions),
                        ),
                      Padding(
                        padding: const EdgeInsets.only(top: 90),
                        child: ProfileHeaderCard(
                          profile: _controller.profile,
                          isOwnProfile: widget.isOwnProfile,
                          onEditProfile: _openEditProfile,
                          onShare: _openShare,
                          onSettings: _openSettings,
                          onFollow: _followProfile,
                          isFollowing: _controller.isFollowing,
                          isFollowBusy: _controller.isFollowBusy,
                          onMessage: _messageProfile,
                          onChangePhoto: _openEditProfile,
                          onRatingTap: () => _controller.selectSection(ProfileSection.reviews),
                          onFollowingTap: () => _openFollowList(FollowListKind.following),
                          onFollowersTap: () => _openFollowList(FollowListKind.followers),
                          onListingsTap: _showListings,
                        ),
                      ),
                    ],
                  ),
                ),
                const SliverToBoxAdapter(child: SizedBox(height: 34)),
                // Lifetime earnings are the owner's alone: not built at all
                // for anyone else looking at this profile.
                if (_controller.isViewingOwnAccount && _controller.earnings != null)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
                      child: _EarningsBanner(
                        total: _controller.earnings!.totalEarned,
                        completedOrders: _controller.earnings!.completedOrders,
                        onTap: _openEarnings,
                      ),
                    ),
                  ),
                // Your own private profile: a reminder of what others see.
                if (widget.isOwnProfile && _controller.profile.isPrivate)
                  const SliverToBoxAdapter(
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(16, 0, 16, 16),
                      child: _PrivateNote(
                        text: 'Your profile is private. Others see only your name and photo. '
                            'Change it in Account settings.',
                      ),
                    ),
                  ),
                // Someone else's private profile: nothing past the header.
                if (!widget.isOwnProfile && _controller.profile.isPrivate)
                  const SliverToBoxAdapter(
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(16, 8, 16, 0),
                      child: _PrivateNote(
                        text: 'This profile is private. Their listings still show in search and on the map.',
                        large: true,
                      ),
                    ),
                  )
                else ...[
                SliverToBoxAdapter(
                  key: _sectionTabsKey,
                  child: ProfileSectionTabBar(
                    selectedSection: _controller.selectedSection,
                    showSavedTab: widget.isOwnProfile,
                    showOrdersTab: widget.isOwnProfile,
                    onSectionSelected: (section) {
                      if (!widget.isOwnProfile &&
                          (section == ProfileSection.saved || section == ProfileSection.orders)) {
                        return;
                      }
                      if (section == ProfileSection.orders) _orders.load();
                      _controller.selectSection(section);
                    },
                  ),
                ),
                // Slivers, so a long list of listings, orders or reviews only
                // builds (and loads the photos of) the cards scrolled into view.
                ..._buildSectionSlivers(),
                ],
                const SliverToBoxAdapter(child: SizedBox(height: 28)),
              ],
            );
          },
        )),
      ),
      // The tab's own profile sits under the shell's bar. A pushed profile
      // draws the bar itself; its Profile item leads back to your own.
      bottomNavigationBar: widget.isTabRoot ? null : const KuboBottomNavigationBar.detached(),
    );
    // The tab's profile scrolls under the shell, which hides its own bar; a
    // pushed profile hides the bar it draws.
    return widget.isTabRoot ? page : HideOnScrollScope(child: page);
  }

  List<Widget> _buildSectionSlivers() {
    switch (_controller.selectedSection) {
      case ProfileSection.listings:
        return _buildListingsSection();
      case ProfileSection.reviews:
        return _buildReviewsSection();
      case ProfileSection.about:
        return [SliverToBoxAdapter(child: _buildAboutSection())];
      case ProfileSection.saved:
        return _buildSavedSection();
      case ProfileSection.orders:
        return _buildOrdersSection();
    }
  }

  // A message, spinner or empty state in place of a list.
  static List<Widget> _boxSliver(Widget child) => [SliverToBoxAdapter(child: child)];

  // Two listing cards a row, built as they scroll into view.
  static Widget _listingGridSliver(int count, Widget Function(int index) card) {
    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 0),
      sliver: SliverGrid.builder(
        itemCount: count,
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          mainAxisSpacing: 18,
          crossAxisSpacing: 12,
          childAspectRatio: 0.72,
        ),
        itemBuilder: (context, index) => card(index),
      ),
    );
  }

  List<Widget> _buildOrdersSection() {
    final orders = _orders.orders;
    final userId = AuthService.currentUserId ?? 0;
    if (_orders.isLoading && orders.isEmpty) {
      return _boxSliver(const Padding(
        padding: EdgeInsets.all(32),
        child: Center(child: CircularProgressIndicator(color: AppColors.green)),
      ));
    }
    final error = _orders.errorMessage;
    if (error != null && orders.isEmpty) {
      return _boxSliver(ProfileEmptyState(
        title: 'Could not load orders',
        message: error,
        actionLabel: 'Retry',
        onActionPressed: _orders.load,
      ));
    }
    if (orders.isEmpty) {
      return _boxSliver(ProfileEmptyState(
        title: 'No orders yet',
        message: 'When an offer is accepted, arrange pickup or delivery from the chat and it shows up here.',
        actionLabel: 'Browse Listings',
        onActionPressed: _navigateHomeToExplore,
      ));
    }

    final shown = orders
        .where((order) => switch (_orderFilter) {
              OrderSideFilter.all => true,
              OrderSideFilter.bought => order.isBuyer(userId),
              OrderSideFilter.sold => !order.isBuyer(userId),
            })
        .toList(growable: false);

    return [
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 18, 16, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: PopupMenuButton<OrderSideFilter>(
                  tooltip: 'Filter orders',
                  initialValue: _orderFilter,
                  onSelected: (filter) => setState(() => _orderFilter = filter),
                  itemBuilder: (_) => [
                    for (final filter in OrderSideFilter.values)
                      PopupMenuItem(value: filter, child: Text(_orderFilterLabel(filter))),
                  ],
                  child: _PillButton(label: 'Show: ${_orderFilterLabel(_orderFilter)}', fontSize: 12),
                ),
              ),
              const SizedBox(height: 14),
              if (shown.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  child: Text(
                    _orderFilter == OrderSideFilter.bought
                        ? 'You have not bought anything yet.'
                        : 'You have not sold anything yet.',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: AppColors.gray, fontSize: 13),
                  ),
                ),
            ],
          ),
        ),
      ),
      SliverPadding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        sliver: SliverList.builder(
          itemCount: shown.length,
          itemBuilder: (context, index) => Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: OrderCard(
              order: shown[index],
              userId: userId,
              onTap: () => _openOrder(shown[index].id),
            ),
          ),
        ),
      ),
    ];
  }

  String _orderFilterLabel(OrderSideFilter filter) => switch (filter) {
        OrderSideFilter.all => 'All',
        OrderSideFilter.bought => 'Bought',
        OrderSideFilter.sold => 'Sold',
      };

  List<Widget> _buildListingsSection() {
    final listings = _controller.listings;
    if (listings.isEmpty) {
      return _boxSliver(ProfileEmptyState(
        title: 'No listings yet',
        message: widget.isOwnProfile
            ? 'Your listings will appear here once you add them.'
            : 'This profile has not posted any listings yet.',
        actionLabel: widget.isOwnProfile ? 'Create Listing' : null,
        onActionPressed: widget.isOwnProfile ? _openCreateListing : null,
      ));
    }

    return [
      _listingGridSliver(listings.length, (index) {
        final listing = listings[index];
        final canManage =
            widget.isOwnProfile &&
            listing.isOwnedBy(AuthService.currentUserId);
        return KuboListingCard(
          listing: listing,
          onManage: canManage ? () => _manageListing(listing) : null,
          onChanged: _controller.loadListings,
        );
      }),
    ];
  }

  List<Widget> _buildReviewsSection() {
    if (!_controller.reviewsLoaded) {
      return _boxSliver(const Padding(
        padding: EdgeInsets.all(32),
        child: Center(child: CircularProgressIndicator(color: AppColors.green)),
      ));
    }
    if (!_controller.hasAnyReviews) {
      return _boxSliver(ProfileEmptyState(
        title: 'No reviews yet',
        message: widget.isOwnProfile
            ? 'After a completed order, buyers and sellers you deal with can rate you here.'
            : 'This profile has no reviews yet.',
        actionLabel: widget.isOwnProfile ? 'Share Profile' : null,
        onActionPressed: widget.isOwnProfile ? _openShare : null,
      ));
    }

    final reviews = _controller.reviews;
    final stars = _controller.starFilter;
    return [
      SliverToBoxAdapter(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 18, 16, 0),
              child: RatingSummaryCard(summary: _controller.ratingSummary),
            ),
            const SizedBox(height: 12),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  for (final filter in ReviewerFilter.values) ...[
                    _FilterChoice(
                      label: switch (filter) {
                        ReviewerFilter.all => 'All',
                        ReviewerFilter.buyers => 'From Buyers',
                        ReviewerFilter.sellers => 'From Sellers',
                      },
                      selected: _controller.reviewerFilter == filter,
                      onTap: () => _controller.setReviewFilters(reviewer: filter),
                    ),
                    const SizedBox(width: 8),
                  ],
                  PopupMenuButton<int>(
                    tooltip: 'Filter by stars',
                    initialValue: stars ?? 0,
                    onSelected: (value) => _controller.setReviewFilters(stars: () => value == 0 ? null : value),
                    itemBuilder: (_) => [
                      const PopupMenuItem<int>(value: 0, child: Text('All Stars')),
                      for (var star = 5; star >= 1; star--)
                        PopupMenuItem<int>(value: star, child: Text('$star star${star == 1 ? '' : 's'}')),
                    ],
                    child: _PillButton(label: stars == null ? '★ All stars' : '★ $stars', fontSize: 12),
                  ),
                  const SizedBox(width: 8),
                  PopupMenuButton<ReviewSort>(
                    tooltip: 'Sort reviews',
                    initialValue: _controller.reviewSort,
                    onSelected: (sort) => _controller.setReviewFilters(sort: sort),
                    itemBuilder: (_) => const [
                      PopupMenuItem(value: ReviewSort.newest, child: Text('Newest')),
                      PopupMenuItem(value: ReviewSort.highest, child: Text('Highest Rated')),
                      PopupMenuItem(value: ReviewSort.lowest, child: Text('Lowest Rated')),
                    ],
                    child: _PillButton(
                      label: 'Sort: ${switch (_controller.reviewSort) {
                        ReviewSort.newest => 'Newest',
                        ReviewSort.highest => 'Highest',
                        ReviewSort.lowest => 'Lowest',
                      }}',
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            if (reviews.isEmpty)
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: Text('No reviews match these filters.', style: TextStyle(color: AppColors.gray, fontSize: 13)),
              ),
          ],
        ),
      ),
      SliverList.builder(
        itemCount: reviews.length,
        itemBuilder: (context, index) => ReviewCard(review: reviews[index]),
      ),
    ];
  }

  Widget _buildAboutSection() {
    final profile = _controller.profile;
    // Only what the account has filled in gets a row.
    final details = <Widget>[
      if (profile.joinedLabel.isNotEmpty)
        _DetailRow(icon: Icons.calendar_today_outlined, label: 'Date Joined', value: profile.joinedLabel),
      if (profile.businessName.isNotEmpty)
        _DetailRow(icon: Icons.storefront_outlined, label: 'Business', value: profile.businessName),
      if (profile.businessType.isNotEmpty)
        _DetailRow(icon: Icons.category_outlined, label: 'Type', value: profile.businessType),
      if (profile.locationLabel.isNotEmpty)
        _DetailRow(icon: Icons.location_on_outlined, value: profile.locationLabel),
      // Only there when the account shows it (the server leaves it out
      // otherwise); on your own profile, whatever you saved.
      if (profile.contactNumber.isNotEmpty)
        _DetailRow(icon: Icons.phone_outlined, label: 'Contact', value: profile.contactNumber),
      if (profile.username.isNotEmpty)
        _DetailRow(icon: Icons.person_outline, value: profile.username),
    ];

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 22, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'About',
            style: TextStyle(
              color: AppColors.black,
              fontSize: 18,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 8),
          if (profile.about.isNotEmpty)
            Text(
              profile.about,
              style: const TextStyle(
                color: AppColors.black,
                fontSize: 15,
                height: 1.3,
              ),
            )
          else ...[
            // No bio written yet: say so, and on your own profile offer the
            // way to add one.
            Text(
              widget.isOwnProfile
                  ? 'You have not written a bio yet. Tell buyers what you grow and where.'
                  : 'No bio yet.',
              style: const TextStyle(color: AppColors.gray, fontSize: 15, height: 1.3),
            ),
            if (widget.isOwnProfile && AuthService.currentUser != null)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: _openEditProfile,
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.green,
                    padding: EdgeInsets.zero,
                  ),
                  child: const Text('Add a Bio', style: TextStyle(fontWeight: FontWeight.w700)),
                ),
              ),
          ],
          if (details.isNotEmpty) ...[
            const SizedBox(height: 24),
            const Text(
              'Account Details',
              style: TextStyle(
                color: AppColors.black,
                fontSize: 18,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 12),
            for (final (index, row) in details.indexed) ...[
              if (index > 0) const SizedBox(height: 14),
              row,
            ],
          ],
          const SizedBox(height: 24),
          const Text(
            'Profile Analytics',
            style: TextStyle(
              color: AppColors.black,
              fontSize: 18,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _AnalyticsCard(
                  label: 'Followers',
                  value: _controller.profile.followersCount.toString(),
                  accent: AppColors.green,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _AnalyticsCard(
                  label: 'Listings',
                  value: _controller.profile.listingCount.toString(),
                  accent: AppColors.black,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _AnalyticsCard(
                  label: 'Rating',
                  value: _controller.ratingSummary.hasReviews
                      ? _controller.ratingSummary.average!.toStringAsFixed(1)
                      : '—',
                  accent: AppColors.green,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _AnalyticsCard(
                  label: 'Reviews',
                  value: _controller.profile.reviewCount.toString(),
                  accent: AppColors.gray,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          // Public trust signals. Earnings are never among them.
          Row(
            children: [
              Expanded(
                child: _AnalyticsCard(
                  label: 'Completed Orders',
                  value: _controller.profile.completedOrders.toString(),
                  accent: AppColors.green,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _AnalyticsCard(
                  label: 'Member Since',
                  value: _controller.profile.joinedLabel.isEmpty ? '—' : _controller.profile.joinedLabel,
                  accent: AppColors.black,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // Reached from Account settings (the gear in the header). Ends the session
  // and drops the whole navigator stack so no screen from the old account
  // stays mounted behind the login page.
  Future<void> _logout() => confirmAndLogOut(context);

  List<Widget> _buildSavedSection() {
    final savedListings = _controller.savedListings;
    if (savedListings.isEmpty) {
      return _boxSliver(ProfileEmptyState(
        title: 'No saved listings yet',
        message: 'Saved items will appear here when you favorite a listing.',
        actionLabel: 'Browse Listings',
        onActionPressed: _navigateHomeToExplore,
      ));
    }

    return [_listingGridSliver(savedListings.length, (index) => KuboListingCard(listing: savedListings[index]))];
  }

  void _navigateHomeToExplore() {
    AppShellController.instance.goTo(AppTab.home);
  }
}

/// A lock and a line of text in a soft box: "This profile is private".
class _PrivateNote extends StatelessWidget {
  const _PrivateNote({required this.text, this.large = false});

  final String text;
  final bool large;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(large ? 20 : 12),
      decoration: BoxDecoration(
        color: AppColors.softBackground,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          Icon(Icons.lock_outline, size: large ? 26 : 18, color: AppColors.gray),
          SizedBox(width: large ? 14 : 10),
          Expanded(
            child: Text(
              text,
              style: TextStyle(color: AppColors.black, fontSize: large ? 14 : 12, height: 1.35),
            ),
          ),
        ],
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({required this.icon, required this.value, this.label});

  final IconData icon;
  final String value;
  final String? label;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 28, color: AppColors.black),
        const SizedBox(width: 14),
        Expanded(
          child: Text(
            label == null ? value : '$label | $value',
            style: const TextStyle(
              color: AppColors.black,
              fontSize: 16,
              height: 1.35,
            ),
          ),
        ),
      ],
    );
  }
}

/// Pill-shaped label used as the face of the star / sort menus.
class _PillButton extends StatelessWidget {
  const _PillButton({
    required this.label,
    required this.fontSize,
  });

  final String label;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(label, style: TextStyle(color: AppColors.black, fontSize: fontSize, fontWeight: FontWeight.w600)),
          const SizedBox(width: 2),
          const Icon(Icons.arrow_drop_down, size: 18, color: AppColors.gray),
        ],
      ),
    );
  }
}

class _FilterChoice extends StatelessWidget {
  const _FilterChoice({required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? AppColors.green : AppColors.white,
      shape: StadiumBorder(side: BorderSide(color: selected ? AppColors.green : AppColors.border)),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          child: Text(
            label,
            style: TextStyle(
              color: selected ? AppColors.white : AppColors.black,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }
}

/// Owner-only shortcut to Lifetime earnings, under the profile header.
class _EarningsBanner extends StatelessWidget {
  const _EarningsBanner({required this.total, required this.completedOrders, required this.onTap});

  final double total;
  final int completedOrders;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.green.withValues(alpha: 0.08),
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: const BoxDecoration(color: AppColors.green, shape: BoxShape.circle),
                child: const Icon(Icons.savings_outlined, color: AppColors.white, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Lifetime Earnings', style: TextStyle(color: AppColors.gray, fontSize: 12, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 2),
                    Text(
                      formatPeso(total),
                      style: const TextStyle(color: AppColors.black, fontSize: 20, fontWeight: FontWeight.w900),
                    ),
                  ],
                ),
              ),
              Text(
                completedOrders == 0 ? 'See Details' : '$completedOrders sold',
                style: const TextStyle(color: AppColors.green, fontSize: 12, fontWeight: FontWeight.w700),
              ),
              const Icon(Icons.chevron_right, color: AppColors.green),
            ],
          ),
        ),
      ),
    );
  }
}

class _AnalyticsCard extends StatelessWidget {
  const _AnalyticsCard({
    required this.label,
    required this.value,
    required this.accent,
  });

  final String label;
  final String value;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(color: AppColors.gray, fontSize: 12)),
          const SizedBox(height: 8),
          Text(
            value,
            style: TextStyle(
              color: accent,
              fontSize: 22,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}