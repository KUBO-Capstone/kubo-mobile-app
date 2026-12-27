import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../../../core/constants/app_assets.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/widgets/app_svg_icon.dart';
import '../../../l10n/l10n.dart';
import '../../../shared/data/synthetic_records.dart';
import '../../../shared/data/listing_feed_cache.dart';
import '../../../shared/data/listing_service.dart';
import '../../../shared/data/bagsakan_service.dart';
import '../models/bagsakan_center.dart';
import '../models/location_result.dart';
import '../widgets/listings_map.dart';
import '../widgets/location_filter_sheet.dart';
import '../widgets/map_result_cards.dart';
import '../../../shared/widgets/kubo_photo_grid.dart';
import '../../../shared/widgets/kubo_hide_on_scroll.dart';
import '../../../shared/widgets/kubo_icon_action_button.dart';
import '../../../shared/widgets/kubo_listing_card.dart';
import '../../../shared/widgets/kubo_location_badge.dart';
import '../../../shared/widgets/kubo_skeleton.dart';
import '../../../shared/widgets/language_picker.dart';
import '../../chat/providers/messages_controller.dart';
import '../../chat/screens/messages_page.dart';
import '../../guide/screens/guide_page.dart';
import '../../login/widgets/log_out_flow.dart';
import '../../notification/providers/notification_badge_controller.dart';
import '../../notification/screens/notification_page.dart';
import '../../report/screens/report_page.dart';
import '../../saved/providers/saved_listings_controller.dart';
import '../../saved/screens/saved_listings_page.dart';
import '../../shell/providers/app_shell_controller.dart';
import '../widgets/drawer_list_tile.dart';
import '../../../shared/widgets/kubo_view_toggle_button.dart';

/// Controls which explore presentation the user is currently viewing.
enum ExploreViewMode { list, map }

/// Home tab: the listing feed with region and distance filters, a map view,
/// and shortcuts to notifications, saved listings and messages.
class ExplorePage extends StatefulWidget {
  static const defaultLocationLabel = 'All';

  const ExplorePage({
    super.key,
    this.initialLocationLabel = defaultLocationLabel,
  });

  /// Route name used by the app shell when opening the explore/home screen.
  static const routeName = '/explore';

  /// Location label passed in from onboarding so the header can show a real place.
  final String initialLocationLabel;

  @override
  State<ExplorePage> createState() => _ExplorePageState();
}

class _ExplorePageState extends State<ExplorePage> with SingleTickerProviderStateMixin {
  // Region filters displayed as chips across the top of the listing feed.
  static const List<String> _regionFilters = <String>[
    'All',
    'Region I',
    'Region II',
    'Region III',
    'Region IV-A',
    'Region IV-B',
    'Region V',
    'Region VI',
    'Region VII',
    'Region VIII',
    'Region IX',
    'Region X',
    'Region XI',
    'Region XII',
    'Region XIII',
    'NCR',
    'CAR',
    'BARMM',
  ];

  final ListingService _listingService = ListingService();
  final BagsakanService _bagsakanService = BagsakanService();

  /// Inbox summary for the unread badge on the chat icon. Loaded on entry and
  /// again whenever the inbox pops back to this screen.
  final MessagesController _messages = MessagesController();
  /// Map View: every listing, filtered here for the pins. Fetched the first
  /// time the map is opened, not on launch: List View pages instead.
  List<SyntheticListingRecord> _allListings = const <SyntheticListingRecord>[];
  bool _mapListingsRequested = false;

  /// Why the map's listings could not be fetched, or null.
  String? _mapLoadError;

  List<BagsakanCenter> _allCenters = const <BagsakanCenter>[];

  /// List View: the feed's pages loaded so far, newest first, already
  /// narrowed by the region chip or radius on the server. Starts as the page
  /// cached from last time, when there is one, while the fresh one loads.
  List<SyntheticListingRecord> _feed = const <SyntheticListingRecord>[];

  /// Asks for the next page; null once the last page is in.
  String? _feedCursor;

  /// A next page is on its way; a small spinner shows under the grid.
  bool _loadingMore = false;

  /// The last next-page fetch failed; "Tap to retry" shows under the grid,
  /// and scrolling does not keep retrying on its own.
  bool _loadMoreFailed = false;

  /// Bumped for every first-page fetch (a refresh or a filter change), so a
  /// page that arrives for an older feed is dropped.
  int _feedGeneration = 0;

  /// A first-page fetch is on its way. Cards cached from last time stay on
  /// screen meanwhile, but no next page is asked for: their cursor may not
  /// follow the fresh first page, which replaces them when it lands.
  bool _revalidating = false;

  /// True until the feed's first page (or the cached one) is in; the grid
  /// shows placeholder cards meanwhile rather than claiming there are no
  /// listings.
  bool _isLoading = true;

  /// Message shown when the listing fetch itself failed, so a network problem
  /// is not mistaken for an empty region.
  String? _loadError;

  /// Which pin set the map is showing. Products lead; bagsakan centers are the
  /// secondary mode behind the warehouse toggle.
  MapPinMode _pinMode = MapPinMode.products;

  /// Collapses the map to a strip so the cards below get the screen. Driven
  /// only by the map's corner control; scrolling leaves the map alone.
  bool _mapMinimized = false;

  /// Point the radius filter is measured from, set via the location sheet.
  /// Null means no distance filter is active and only the region chips apply.
  LocationResult? _focusLocation;

  /// Radius in kilometres around [_focusLocation].
  double _radiusKm = 25;

  /// Locations picked earlier this session, most recent first.
  final List<LocationResult> _recentLocations = <LocationResult>[];

  /// Fallback or onboarding-provided location shown in the top-right badge.
  late String _accountLocationLabel;

  /// Currently selected region chip used to narrow the listing feed.
  String _selectedRegionFilter = 'All';

  /// Current content presentation mode for the explore body.
  ExploreViewMode _viewMode = ExploreViewMode.list;

  final ScrollController _scroll = ScrollController();
  final GlobalKey<RefreshIndicatorState> _refreshKey = GlobalKey<RefreshIndicatorState>();

  /// The map in Map View. A swipe that starts on it pans the map instead of
  /// switching views.
  final GlobalKey _mapKey = GlobalKey();

  /// How far the feed is pushed sideways, in pixels: it follows a swipe
  /// between List View and Map View, and slides the views in and out.
  late final AnimationController _shift = AnimationController.unbounded(vsync: this);

  /// Distance of the swipe in progress, before resistance.
  double _swipeDx = 0;
  bool _switchingView = false;
  late final StreamSubscription<AppTab> _reselected;
  late final StreamSubscription<void> _listingsChanged;

  @override
  void initState() {
    super.initState();
    // Keep the onboarding location label usable even when the caller passes blank text.
    _accountLocationLabel =
        widget.initialLocationLabel.trim().isEmpty
        ? ExplorePage.defaultLocationLabel
            : widget.initialLocationLabel;
    // Last time's first page at once, then the fresh one over it.
    _restoreCachedFeed();
    _loadFeed();
    _loadCenters();
    _scroll.addListener(_loadMoreNearBottom);
    // Explore is the landing screen after login, so this is where the hearts
    // on every grid get their initial state (and re-key on a different user).
    SavedListingsController.instance.loadIds();
    _messages.load();
    NotificationBadgeController.instance.refresh();
    // Tapping Home again scrolls back to the top, then refreshes.
    _reselected = AppShellController.instance.onReselect(
      AppTab.home,
      () => scrollToTopOr(_scroll, () => _refreshKey.currentState?.show()),
    );
    // A listing posted, edited or removed anywhere shows up here at once.
    _listingsChanged = AppShellController.instance.listingsChanged.listen((_) {
      _loadFeed();
      if (_mapListingsRequested) _loadListings();
    });
  }

  @override
  void dispose() {
    _reselected.cancel();
    _listingsChanged.cancel();
    _shift.dispose();
    _scroll.dispose();
    _listingService.dispose();
    _bagsakanService.dispose();
    _messages.dispose();
    super.dispose();
  }

  /// The view a swipe in [dx]'s direction leads to: right to left goes from
  /// List View to Map View, left to right comes back. Null when there is
  /// nothing further that way.
  ExploreViewMode? _viewToward(double dx) {
    if (dx < 0 && _viewMode == ExploreViewMode.list) return ExploreViewMode.map;
    if (dx > 0 && _viewMode == ExploreViewMode.map) return ExploreViewMode.list;
    return null;
  }

  /// Whether a swipe starting at [position] (global) may switch views. Not
  /// on the map, which pans with it, and not on the left edge, which opens
  /// the menu.
  bool _swipeMayStartAt(Offset position) {
    final edge = 24 + MediaQuery.paddingOf(context).left;
    if (position.dx < edge) return false;
    if (_viewMode != ExploreViewMode.map) return true;
    final map = _mapKey.currentContext?.findRenderObject();
    if (map is! RenderBox || !map.hasSize) return true;
    final rect = map.localToGlobal(Offset.zero) & map.size;
    return !rect.contains(position);
  }

  void _onSwipeStart(DragStartDetails details) {
    if (_switchingView) return;
    _shift.stop();
    _swipeDx = 0;
  }

  // The feed follows the finger, with some resistance; toward a view that
  // is not there it barely moves, so it is clear nothing is that way.
  void _onSwipeUpdate(DragUpdateDetails details) {
    if (_switchingView) return;
    _swipeDx += details.primaryDelta ?? 0;
    final resistance = _viewToward(_swipeDx) == null ? 0.12 : 0.45;
    _shift.value = _swipeDx * resistance;
  }

  void _onSwipeEnd(DragEndDetails details) {
    if (_switchingView) return;
    final velocity = details.primaryVelocity ?? 0;
    final width = MediaQuery.sizeOf(context).width;
    // Far enough (a fifth of the screen) or flicked.
    final dx = _swipeDx.abs() > width / 5 ? _swipeDx : (velocity.abs() > 500 ? velocity : 0.0);
    final target = dx == 0 ? null : _viewToward(dx);
    _swipeDx = 0;
    if (target == null) {
      _shift.animateTo(0, duration: const Duration(milliseconds: 220), curve: Curves.easeOutCubic);
    } else {
      _switchView(target);
    }
  }

  /// Slides the current view out and [mode] in, toward the side it lives
  /// on: Map View to the right of List View.
  Future<void> _switchView(ExploreViewMode mode) async {
    if (mode == _viewMode || _switchingView) return;
    _switchingView = true;
    final width = MediaQuery.sizeOf(context).width;
    final direction = mode == ExploreViewMode.map ? -1.0 : 1.0;
    try {
      await _shift.animateTo(
        direction * width * 0.35,
        duration: const Duration(milliseconds: 130),
        curve: Curves.easeInCubic,
      );
      if (!mounted) return;
      setState(() => _viewMode = mode);
      if (mode == ExploreViewMode.map && !_mapListingsRequested) _loadListings();
      _shift.value = -direction * width * 0.35;
      await _shift.animateTo(0, duration: const Duration(milliseconds: 240), curve: Curves.easeOutCubic);
    } on TickerCanceled {
      // The page went away mid-slide.
    } finally {
      _switchingView = false;
    }
  }

  // Collapses or restores the map from the control in its corner.
  void _toggleMapMinimized() {
    setState(() => _mapMinimized = !_mapMinimized);
  }

  Future<void> _loadCenters() async {
    try {
      final centers = await _bagsakanService.fetchCenters();
      if (mounted) setState(() => _allCenters = centers);
    } catch (error) {
      // A center fetch failure only empties the secondary map mode, so it does
      // not clear the listings or claim the whole screen failed.
      debugPrint('Bagsakan center fetch failed: $error');
      if (mounted && _allCenters.isEmpty) setState(() => _allCenters = const <BagsakanCenter>[]);
    }
  }

  /// Map View's listings, all at once: every pin has to be there. Returns
  /// false when the fetch failed; a failed refresh keeps the pins shown.
  Future<bool> _loadListings() async {
    _mapListingsRequested = true;
    try {
      // Sold-out listings come too; the map leaves them out itself.
      final listings = await _listingService.fetchListings(includeUnavailable: true);
      if (mounted) {
        setState(() {
          _allListings = listings;
          _mapLoadError = null;
        });
      }
      return true;
    } catch (error) {
      debugPrint('Map listing fetch failed: $error');
      if (mounted && _allListings.isEmpty) {
        setState(() => _mapLoadError = tr('Could not reach the Kubo server. Pull down to try again.'));
      }
      return false;
    }
  }

  /// "Within N km" for the feed request; only with no region chip picked,
  /// the same rule [_withinRadius] applies on the map.
  ({double latitude, double longitude, double radiusKm})? get _nearFilter {
    final focus = _focusLocation;
    if (_selectedRegionFilter != 'All' || focus == null) return null;
    return (latitude: focus.latitude, longitude: focus.longitude, radiusKm: _radiusKm);
  }

  /// Shows last time's first page while the fresh one is on its way, if
  /// nothing has arrived yet and no filter is on.
  Future<void> _restoreCachedFeed() async {
    final cached = await ListingFeedCache.instance.read();
    if (cached == null || cached.listings.isEmpty || !mounted) return;
    if (!_isLoading || _feed.isNotEmpty || _hasActiveFilter) return;
    setState(() {
      _feed = cached.listings;
      _feedCursor = cached.nextCursor;
      _isLoading = false;
    });
  }

  /// The feed's first page for the filters now on, replacing what is shown.
  /// Returns false when it failed; the feed shown, if any, stays.
  Future<bool> _loadFeed() async {
    final generation = ++_feedGeneration;
    final unfiltered = !_hasActiveFilter;
    _revalidating = true;
    try {
      final page = await _listingService.fetchFeedPage(region: _selectedRegionFilter, near: _nearFilter);
      if (!mounted || generation != _feedGeneration) return true;
      _revalidating = false;
      setState(() {
        _feed = page.listings;
        _feedCursor = page.nextCursor;
        _loadingMore = false;
        _loadMoreFailed = false;
        _loadError = null;
        _isLoading = false;
      });
      // What Home opens on next time.
      if (unfiltered) unawaited(ListingFeedCache.instance.write(page));
      _loadMoreIfScreenNotFull();
      return true;
    } catch (error) {
      debugPrint('Explore feed fetch failed: $error');
      if (!mounted || generation != _feedGeneration) return false;
      _revalidating = false;
      setState(() {
        _isLoading = false;
        _loadingMore = false;
        if (_feed.isEmpty) {
          _loadError = tr('Could not reach the Kubo server. Pull down to try again.');
        }
      });
      return false;
    }
  }

  /// A filter changed: the feed starts over from its first page, with
  /// placeholder cards until it is in.
  void _reloadFeedForFilters() {
    setState(() {
      _feed = const <SyntheticListingRecord>[];
      _feedCursor = null;
      _loadingMore = false;
      _loadMoreFailed = false;
      _loadError = null;
      _isLoading = true;
    });
    _loadFeed();
  }

  /// Appends the next page. Cards already shown are not added twice.
  Future<void> _loadMoreFeed() async {
    final cursor = _feedCursor;
    if (cursor == null || _loadingMore || _isLoading || _revalidating) return;
    final generation = _feedGeneration;
    setState(() {
      _loadingMore = true;
      _loadMoreFailed = false;
    });
    try {
      final page = await _listingService.fetchFeedPage(
        cursor: cursor,
        region: _selectedRegionFilter,
        near: _nearFilter,
      );
      if (!mounted || generation != _feedGeneration) return;
      final shown = <int?>{for (final listing in _feed) listing.productId};
      setState(() {
        _feed = [
          ..._feed,
          ...page.listings.where((listing) => listing.productId == null || shown.add(listing.productId)),
        ];
        _feedCursor = page.nextCursor;
        _loadingMore = false;
      });
      _loadMoreIfScreenNotFull();
    } catch (error) {
      debugPrint('Explore next page failed: $error');
      if (!mounted || generation != _feedGeneration) return;
      setState(() {
        _loadingMore = false;
        _loadMoreFailed = true;
      });
    }
  }

  /// Scroll listener: the next page starts loading well before the last
  /// card, so scrolling rarely meets the spinner.
  void _loadMoreNearBottom() {
    if (_viewMode != ExploreViewMode.list || _loadMoreFailed || !_scroll.hasClients) return;
    if (_scroll.position.extentAfter < 800) _loadMoreFeed();
  }

  /// A page too short to scroll would never reach the bottom; load on.
  void _loadMoreIfScreenNotFull() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _loadMoreNearBottom();
    });
  }

  Future<void> _refresh() async {
    final results = await Future.wait<Object?>([
      _viewMode == ExploreViewMode.map ? _loadListings() : _loadFeed(),
      if (_viewMode == ExploreViewMode.list && _mapListingsRequested) _loadListings(),
      _loadCenters(),
      _messages.load(silent: true),
      NotificationBadgeController.instance.refresh(),
      SavedListingsController.instance.loadIds(),
    ]);
    if (!mounted) return;
    final shown = _viewMode == ExploreViewMode.map ? _allListings : _feed;
    if (results.first == false && shown.isNotEmpty) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text(tr('Could not refresh. Check your connection and try again.'))),
        );
    }
  }

  // Trims a region label down to the part the filter chips use.
  //
  // Seed data stores "Region III" while addresses saved through the app come
  // from philippines_rpcmb as "Region III - Central Luzon". Without this both
  // views would silently drop every seller who registered in the app.
  static String _normalizeRegion(String label) {
    final separatorIndex = label.indexOf(' - ');
    final trimmed =
        separatorIndex == -1 ? label : label.substring(0, separatorIndex);
    return trimmed.trim().toUpperCase();
  }

  // True when a point falls inside the active radius. The radius sits
  // alongside the region chips rather than replacing them, so both narrow the
  // same feed and a point must satisfy each active filter.
  bool _withinRadius(double? latitude, double? longitude) {
    if (_selectedRegionFilter != 'All') {
      return true;
    }
    final focus = _focusLocation;
    if (focus == null) {
      return true;
    }
    if (latitude == null || longitude == null) {
      // Without coordinates there is no way to prove a record is in range, so
      // a distance filter necessarily hides it.
      return false;
    }
    final km = const Distance().as(
      LengthUnit.Kilometer,
      LatLng(focus.latitude, focus.longitude),
      LatLng(latitude, longitude),
    );
    return km <= _radiusKm;
  }

  bool _matchesRegion(String regionLabel) {
    if (_selectedRegionFilter == 'All') {
      return true;
    }
    return _normalizeRegion(regionLabel) ==
        _normalizeRegion(_selectedRegionFilter);
  }

  bool get _hasActiveFilter => _selectedRegionFilter != 'All' || _focusLocation != null;

  // Returns the listings passing both the region chip and the radius filter.
  List<SyntheticListingRecord> get _visibleListings {
    if (!_hasActiveFilter) {
      return _allListings;
    }

    return _allListings
        .where(
          (listing) =>
              _matchesRegion(listing.regionLabel) &&
              _withinRadius(listing.latitude, listing.longitude),
        )
        .toList(growable: false);
  }

  // The map and the cards under it show only what can still be bought; a pin
  // for produce that is gone would send people out for nothing.
  List<SyntheticListingRecord> get _mappableListings =>
      _visibleListings.where((listing) => !listing.isSoldOut).toList(growable: false);

  // Bagsakan centers narrowed by the same two filters as the listings.
  List<BagsakanCenter> get _visibleCenters {
    if (!_hasActiveFilter) {
      return _allCenters;
    }

    return _allCenters
        .where(
          (center) =>
              _matchesRegion(center.regionLabel) &&
              _withinRadius(center.latitude, center.longitude),
        )
        .toList(growable: false);
  }

  // Opens the location sheet from the header badge and applies the result.
  Future<void> _openLocationSheet() async {
    final selection = await showModalBottomSheet<LocationFilterSelection>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder:
          (_) => LocationFilterSheet(
            initialRadiusKm: _radiusKm,
            recentLocations: _recentLocations,
            initialLocation: _focusLocation,
          ),
    );

    if (selection == null || !mounted) {
      return;
    }

    setState(() {
      _focusLocation = selection.location;
      _radiusKm = selection.radiusKm;
      _selectedRegionFilter = 'All';
      _accountLocationLabel = selection.location.label;
      _recentLocations
        ..removeWhere((entry) => entry == selection.location)
        ..insert(0, selection.location);
      if (_recentLocations.length > 5) {
        _recentLocations.removeRange(5, _recentLocations.length);
      }
    });
    _reloadFeedForFilters();
  }

  // Clears the distance filter and restores the account-wide location label.
  void _clearRadius() {
    setState(() {
      _focusLocation = null;
      _accountLocationLabel = ExplorePage.defaultLocationLabel;
    });
    _reloadFeedForFilters();
  }

  void _clearFilters() {
    setState(() {
      _selectedRegionFilter = 'All';
      _focusLocation = null;
      _accountLocationLabel = ExplorePage.defaultLocationLabel;
    });
    _reloadFeedForFilters();
  }

  // Chooses the label shown in the location badge at the top of the screen.
  String get _locationLabel {
    return _selectedRegionFilter == 'All'
        ? _accountLocationLabel
        : _selectedRegionFilter;
  }

  @override
  // Builds the explore layout with filters, listing content, and the bottom nav.
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.white,
      appBar: AppBar(
        backgroundColor: AppColors.white,
        elevation: 0,
        scrolledUnderElevation: 0,
        automaticallyImplyLeading: false,
        leadingWidth: 54,
        leading: Builder(
          builder: (context) {
            return IconButton(
              onPressed: () => AppShellController.instance.openDrawer(context),
              tooltip: tr('Menu'),
              splashRadius: 22,
              icon: const AppSvgIcon(
                assetPath: AppIcons.barsMore,
                size: 22,
                color: AppColors.black,
              ),
            );
          },
        ),
        actions: [
          // Badged with the unread count, like the chat icon.
          AnimatedBuilder(
            animation: NotificationBadgeController.instance,
            builder: (context, _) => KuboIconActionButton(
              assetPath: AppIcons.bellNotification,
              tooltip: tr('Notifications'),
              badgeCount: NotificationBadgeController.instance.unreadCount,
              onTap: () async {
                await Navigator.of(context).pushNamed(NotificationPage.routeName);
                NotificationBadgeController.instance.refresh();
              },
            ),
          ),
          const SizedBox(width: 8),
          KuboIconActionButton(
            assetPath: AppIcons.heartSaved,
            iconSize: 25,
            tooltip: tr('Saved listings'),
            onTap:
                () => Navigator.of(context).pushNamed(SavedListingsPage.routeName),
          ),
          const SizedBox(width: 8),
          AnimatedBuilder(
            animation: _messages,
            builder: (context, _) => KuboIconActionButton(
              assetPath: AppIcons.chat,
              tooltip: tr('Messages'),
              badgeCount: _messages.unreadThreadCount,
              onTap: () async {
                await Navigator.of(context).pushNamed(MessagesPage.routeName);
                // Threads opened from the inbox were marked read; recount.
                _messages.load(silent: true);
              },
            ),
          ),
          const SizedBox(width: 10),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            // List View, Map View and the location badge slide up out of the
            // way while the feed scrolls down, and back on the way up.
            HideOnScroll(
              edge: HideOnScrollEdge.top,
              child: ColoredBox(
                color: AppColors.white,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                  // One line of fixed height; very large text would not fit.
                  child: MediaQuery.withClampedTextScaling(
                    maxScaleFactor: 1.3,
                    child: SizedBox(
                      height: 40,
                      child: Row(
                        children: [
                          KuboViewToggleButton(
                            assetPath: AppIcons.listView,
                            label: tr('List View'),
                            selected: _viewMode == ExploreViewMode.list,
                            onTap: () => _switchView(ExploreViewMode.list),
                          ),
                          const SizedBox(width: 14),
                          KuboViewToggleButton(
                            assetPath: AppIcons.locationDot,
                            label: tr('Map View'),
                            selected: _viewMode == ExploreViewMode.map,
                            onTap: () => _switchView(ExploreViewMode.map),
                          ),
                          const SizedBox(width: 8),
                          // Tapping the badge is how the wireframe opens the
                          // location and radius picker. A long place name is
                          // cut to the room the toggles leave.
                          Expanded(
                            child: Align(
                              alignment: Alignment.centerRight,
                              child: InkWell(
                                onTap: _openLocationSheet,
                                borderRadius: BorderRadius.circular(8),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 4,
                                    vertical: 2,
                                  ),
                                  child: KuboLocationBadge(label: _locationLabel),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                  ),
                  ),
                ),
              ),
            ),
            // Swiping right to left moves from List View to Map View, and
            // left to right back again. Chip rows keep their own swipes:
            // the innermost sideways scroller wins.
            Expanded(
              child: RawGestureDetector(
                gestures: <Type, GestureRecognizerFactory>{
                  _ViewSwipeRecognizer: GestureRecognizerFactoryWithHandlers<_ViewSwipeRecognizer>(
                    () => _ViewSwipeRecognizer(mayStartAt: _swipeMayStartAt),
                    (recognizer) => recognizer
                      ..onStart = _onSwipeStart
                      ..onUpdate = _onSwipeUpdate
                      ..onEnd = _onSwipeEnd
                      ..onCancel = () => _onSwipeEnd(DragEndDetails(primaryVelocity: 0)),
                  ),
                },
                child: AnimatedBuilder(
                  animation: _shift,
                  builder: (context, child) {
                    final width = MediaQuery.sizeOf(context).width;
                    final fade = (_shift.value.abs() / width).clamp(0.0, 1.0);
                    return Opacity(
                      opacity: (1 - fade * 1.4).clamp(0.0, 1.0),
                      child: Transform.translate(offset: Offset(_shift.value, 0), child: child),
                    );
                  },
                  child: _buildFeed(),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFeed() {
    return RefreshIndicator(
      key: _refreshKey,
      color: AppColors.green,
      onRefresh: _refresh,
      child: CustomScrollView(
        controller: _scroll,
        // Pull-to-refresh has to work even when the feed is short.
        physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            sliver: SliverToBoxAdapter(child: _buildFilters()),
          ),
          if (_viewMode == ExploreViewMode.list)
            ..._buildListSlivers()
          else ...[
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              sliver: SliverToBoxAdapter(child: _buildMap()),
            ),
            // The produce rows under the map mirror its pins; a sliver of
            // their own, so only those scrolled into view are built.
            if (_pinMode == MapPinMode.products)
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                sliver: MapListingCards(
                  listings: _mappableListings,
                  loadError: _mapLoadError,
                ),
              ),
          ],
          const SliverToBoxAdapter(child: SizedBox(height: 16)),
        ],
      ),
    );
  }

  Widget _buildFilters() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: kuboChipRowHeight(context, 12, normal: 34),
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            itemCount: _regionFilters.length,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (context, index) {
              final region = _regionFilters[index];
              final isSelected = region == _selectedRegionFilter;
              return ChoiceChip(
                label: Text(
                  tr(region),
                  style: TextStyle(
                    color: isSelected ? AppColors.white : AppColors.black,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                selected: isSelected,
                showCheckmark: false,
                selectedColor: AppColors.green,
                backgroundColor: AppColors.white,
                side: BorderSide(
                  color: isSelected ? AppColors.green : AppColors.border,
                  width: 1,
                ),
                shape: const StadiumBorder(),
                onSelected: (_) {
                  if (region == _selectedRegionFilter) return;
                  setState(() {
                    _selectedRegionFilter = region;
                  });
                  _reloadFeedForFilters();
                },
              );
            },
          ),
        ),
        // The radius filter stacks on top of the region chips, so show
        // it as its own dismissible chip rather than folding it in.
        if (_selectedRegionFilter == 'All' && _focusLocation != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Align(
              alignment: Alignment.centerLeft,
              child: InputChip(
                avatar: const Icon(
                  Icons.my_location,
                  size: 16,
                  color: AppColors.green,
                ),
                label: Text(
                  tr('Within {amount} km of ' '{label}', {'amount': _radiusKm.toStringAsFixed(0), 'label': _focusLocation!.label}),
                  style: const TextStyle(
                    color: AppColors.black,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                backgroundColor: AppColors.softBackground,
                side: const BorderSide(color: AppColors.border),
                onDeleted: _clearRadius,
                onPressed: _openLocationSheet,
              ),
            ),
          ),
      ],
    );
  }

  // The grid is a lazy sliver: only the cards on screen are built, instead
  // of every listing in the feed at once.
  List<Widget> _buildListSlivers() {
    // Already narrowed by the filters on the server.
    final listings = _feed;
    if (_isLoading && listings.isEmpty) {
      return const [
        SliverPadding(
          padding: EdgeInsets.symmetric(horizontal: 16),
          sliver: ListingGridSkeleton.sliver(),
        ),
      ];
    }
    if (listings.isEmpty) {
      return [SliverFillRemaining(hasScrollBody: false, child: _buildEmptyFeed())];
    }
    return [
      SliverPadding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        sliver: SliverGrid(
          gridDelegate: kuboListingGridDelegate(context),
          delegate: SliverChildBuilderDelegate(
            (context, index) => KuboListingCard(listing: listings[index]),
            childCount: listings.length,
          ),
        ),
      ),
      // Under the last card: a spinner while the next page loads, or a way
      // to try again when it failed. The cards above stay usable either way.
      if (_loadingMore || _loadMoreFailed)
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.only(top: 16),
            child: _loadMoreFailed
                ? Center(
                    child: TextButton.icon(
                      onPressed: _loadMoreFeed,
                      icon: const Icon(Icons.refresh_rounded, color: AppColors.green),
                      label: Text(
                        tr('Could not load more listings. Tap to retry'),
                        style: TextStyle(color: AppColors.green, fontWeight: FontWeight.w700),
                      ),
                    ),
                  )
                : const Center(
                    child: SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(strokeWidth: 2.5, color: AppColors.green),
                    ),
                  ),
          ),
        ),
    ];
  }

  // Says why the feed is empty and offers the one thing that would help.
  Widget _buildEmptyFeed() {
    final error = _loadError;
    if (error != null) {
      return _FeedMessage(
        icon: Icons.cloud_off_outlined,
        title: tr('Could not load listings'),
        message: error,
        actionLabel: tr('Try Again'),
        onAction: () => _refreshKey.currentState?.show(),
      );
    }
    if (_hasActiveFilter) {
      return _FeedMessage(
        title: tr('Nothing here yet'),
        message: _focusLocation != null && _selectedRegionFilter == 'All'
            ? tr('No listings within {amount} km of {label}.', {'amount': _radiusKm.toStringAsFixed(0), 'label': _focusLocation!.label})
            : tr('No listings available for this region yet.'),
        actionLabel: tr('Show All Listings'),
        onAction: _clearFilters,
      );
    }
    return _FeedMessage(
      icon: Icons.storefront_outlined,
      title: tr('No listings yet'),
      message: tr('Fresh harvests from local growers will show up here.'),
      actionLabel: tr('Create a Listing'),
      onAction: () => AppShellController.instance.createListing(context),
    );
  }

  Widget _buildMap() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ListingsMap(
          // Swipes that start here pan the map rather than switch views.
          key: _mapKey,
          listings: _mappableListings,
          centers: _visibleCenters,
          pinMode: _pinMode,
          minimized: _mapMinimized,
          regionLabel: _selectedRegionFilter,
          focusLocation:
              _selectedRegionFilter == 'All' ? _focusLocation : null,
          radiusKm: _radiusKm,
          loadError: _mapLoadError,
          onPinModeChanged:
              (mode) => setState(() => _pinMode = mode),
          onToggleMinimized: _toggleMapMinimized,
        ),
        const SizedBox(height: 16),
        // The cards under the map mirror the pins, so switching modes
        // swaps produce cards (MapListingCards, below this) for bagsakan
        // center cards.
        if (_pinMode != MapPinMode.products)
          BagsakanCards(centers: _visibleCenters),
      ],
    );
  }
}

/// Icon, title, explanation and one action, centred in the space left below
/// the filters.
class _FeedMessage extends StatelessWidget {
  const _FeedMessage({
    this.icon,
    required this.title,
    required this.message,
    required this.actionLabel,
    required this.onAction,
  });

  /// Drawn above the title when given; the filtered-out message has none.
  final IconData? icon;
  final String title;
  final String message;
  final String actionLabel;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(32, 24, 32, 48),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 44, color: AppColors.green),
            const SizedBox(height: 12),
          ],
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.black, fontSize: 16, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 6),
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.gray, fontSize: 14, height: 1.4),
          ),
          const SizedBox(height: 16),
          OutlinedButton(
            onPressed: onAction,
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.green,
              side: const BorderSide(color: AppColors.green),
              shape: const StadiumBorder(),
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
            ),
            child: Text(actionLabel, style: const TextStyle(fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }
}

/// The drawer behind Home's menu button. It hangs off the shell's scaffold
/// so it slides over the bottom bar as well.
class ExploreDrawer extends StatefulWidget {
  const ExploreDrawer({super.key});

  @override
  State<ExploreDrawer> createState() => _ExploreDrawerState();
}

class _ExploreDrawerState extends State<ExploreDrawer> {
  // The scaffold only builds the drawer while some of it shows, so this is
  // there from the first moment of opening to the last of closing.
  final _statusBar = OverlayPortalController()..show();

  @override
  Widget build(BuildContext context) {
    // The open menu dims the page, but not the strip behind the status bar
    // (clock, signal, battery): that stays white from edge to edge.
    return OverlayPortal(
      controller: _statusBar,
      overlayChildBuilder: (context) => Positioned(
        top: 0,
        left: 0,
        right: 0,
        height: MediaQuery.paddingOf(context).top,
        child: const IgnorePointer(
          child: ColoredBox(key: Key('explore-menu-status-bar'), color: AppColors.white),
        ),
      ),
      child: _drawer(context),
    );
  }

  Widget _drawer(BuildContext context) {
    // As high as the whole screen, behind the status bar too; SafeArea keeps
    // the entries clear of it.
    return Drawer(
      backgroundColor: AppColors.white,
      child: SafeArea(
        // As high as the screen, so Log Out sits at the bottom; scrolls when
        // the screen is too short for every entry.
        child: CustomScrollView(
          slivers: [
            SliverFillRemaining(
              hasScrollBody: false,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  // Header and List Items
                  children: [
                    SizedBox(
                      height: 50,
                      child: DrawerHeader(
                        margin: EdgeInsets.zero,
                        padding: EdgeInsets.zero,
                        child: Align(
                          alignment: Alignment.bottomLeft,
                          child: Text(
                            tr('Explore Menu'),
                            style: TextStyle(
                              color: AppColors.black,
                              fontSize: 20,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ),

                    const SizedBox(
                      height: 16,
                    ), // gap before list items and header (Explore Menu)

                    DrawerListTile(
                      title: tr('Market'),
                      iconPath: AppIcons.chartLine,
                      onTap: () {
                        Navigator.of(context).pop();
                        AppShellController.instance.goTo(AppTab.market);
                      },
                    ),
                    DrawerListTile(
                      title: tr('Saved'),
                      iconPath: AppIcons.heartSaved,
                      onTap: () {
                        Navigator.of(context).pop();
                        Navigator.of(context).pushNamed(SavedListingsPage.routeName);
                      },
                    ),
                    AnimatedBuilder(
                      animation: NotificationBadgeController.instance,
                      builder: (context, _) => DrawerListTile(
                        title: tr('Notifications'),
                        iconPath: AppIcons.bellNotification,
                        badgeCount: NotificationBadgeController.instance.unreadCount,
                        onTap: () {
                          Navigator.of(context).pop();
                          Navigator.of(context).pushNamed(NotificationPage.routeName);
                        },
                      ),
                    ),
                    DrawerListTile(
                      title: tr('Help and Guide'),
                      iconPath: AppIcons.helpGuide,
                      onTap: () {
                        Navigator.of(context).pop();
                        Navigator.of(context).push(GuidePage.route());
                      },
                    ),
                    DrawerListTile(
                      title: tr('Language'),
                      subtitle: AppLanguageController.instance.value.label,
                      icon: Icons.translate,
                      onTap: () => showLanguageSheet(context),
                    ),
                    DrawerListTile(
                      title: tr('Report'),
                      iconPath: AppIcons.flagReport,
                      onTap: () {
                        Navigator.of(context).pop();
                        Navigator.of(context).pushNamed(ReportPage.routeName);
                      },
                    ),
                    // Pinned to the bottom of the menu, away from everyday entries.
                    const Spacer(),
                    const Divider(color: AppColors.border),
                    DrawerListTile(
                      title: tr('Log Out'),
                      icon: Icons.logout,
                      destructive: true,
                      // Asks over the open menu; logging out clears every screen,
                      // and Cancel leaves the menu as it was.
                      onTap: () => confirmAndLogOut(context),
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

/// A sideways drag over the feed that switches between List View and Map
/// View. It never claims a pointer that comes down where [mayStartAt] says
/// no (the map, the menu's edge), so those keep their own gestures.
class _ViewSwipeRecognizer extends HorizontalDragGestureRecognizer {
  _ViewSwipeRecognizer({required this.mayStartAt}) : super(debugOwner: null);

  final bool Function(Offset globalPosition) mayStartAt;

  @override
  bool isPointerAllowed(PointerEvent event) => mayStartAt(event.position) && super.isPointerAllowed(event);
}
