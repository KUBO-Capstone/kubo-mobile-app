import 'dart:async';

import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../../../core/constants/app_assets.dart';
import '../../../core/constants/app_colors.dart';
import '../../../l10n/l10n.dart';
import '../../../shared/widgets/kubo_back_button.dart';
import '../../../shared/data/synthetic_records.dart';
import '../../../shared/data/listing_service.dart';
import '../../../shared/widgets/kubo_bottom_navigation_bar.dart';
import '../../../shared/widgets/kubo_hide_on_scroll.dart';
import '../../../shared/widgets/kubo_listing_card.dart';
import '../../../shared/widgets/kubo_location_badge.dart';
import '../../../shared/widgets/kubo_search_field.dart';
import '../../../shared/widgets/kubo_skeleton.dart';
import '../../../shared/widgets/kubo_view_toggle_button.dart';
import '../../explore/screens/explore_page.dart';
import '../../explore/models/location_result.dart';
import '../../explore/widgets/location_filter_sheet.dart';
import '../../explore/widgets/listings_map.dart';
import '../../explore/widgets/map_result_cards.dart';
import '../../shell/providers/app_shell_controller.dart';

/// Search results page with list/map toggles over the matching listings.
class SearchResultsPage extends StatefulWidget {
  const SearchResultsPage({
    super.key,
    required this.query,
    this.initialLocationLabel = ExplorePage.defaultLocationLabel,
  });

  /// Route name used if the page is opened directly.
  static const routeName = '/search-results';

  /// Current search term shown in the search field.
  final String query;

  /// Current account location carried from onboarding and other tabs.
  final String initialLocationLabel;

  @override
  State<SearchResultsPage> createState() => _SearchResultsPageState();
}

class _SearchResultsPageState extends State<SearchResultsPage> {
  late final TextEditingController _searchController;
  late final ListingService _listingService;
  late final StreamSubscription<void> _listingsChanged;
  List<SyntheticListingRecord> _listings = const <SyntheticListingRecord>[];

  /// Location and radius used to narrow the current search results.
  LocationResult? _focusLocation;
  double _radiusKm = 25;
  final List<LocationResult> _recentLocations = <LocationResult>[];
  late String _accountLocationLabel;

  /// Term the current results were fetched for; the field can be edited
  /// without changing this until the user submits.
  late String _query;

  /// Set when the fetch failed, so a network problem is not shown as
  /// "no results".
  String? _loadError;

  /// A search is in flight; the grid shows placeholder cards meanwhile.
  bool _isLoading = true;

  /// Counts the loads started, so an answer can tell it is the newest.
  int _loadRequest = 0;

  /// A listing changed while a search was in flight; reload once it is done.
  bool _reloadPending = false;

  bool _isListView = true;

  /// Collapses the map to a strip, same control as the explore tab.
  bool _mapMinimized = false;

  @override
  void initState() {
    super.initState();
    _query = widget.query;
    _searchController = TextEditingController(text: widget.query);
    _listingService = ListingService();
    _accountLocationLabel =
        widget.initialLocationLabel.trim().isEmpty
            ? ExplorePage.defaultLocationLabel
            : widget.initialLocationLabel;
    _loadListings();
    // Stock moved on some listing; results that sold out show it.
    _listingsChanged = AppShellController.instance.listingsChanged.listen((_) => _loadListings(quiet: true));
  }

  @override
  void dispose() {
    _listingsChanged.cancel();
    _searchController.dispose();
    _listingService.dispose();
    super.dispose();
  }

  /// [quiet] reloads behind the results already on screen: no placeholder
  /// cards, and a failure leaves them as they are. [pulled] is a
  /// pull-to-refresh, whose failure is worth a word.
  Future<void> _loadListings({bool quiet = false, bool pulled = false}) async {
    // A search is already in flight, and it may have read the listings from
    // before whatever just changed. Starting another now would only cut it
    // off, so the reload waits and runs once that search is done.
    if (quiet && _isLoading) {
      _reloadPending = true;
      return;
    }
    if (mounted && !_isLoading && !quiet) setState(() => _isLoading = true);
    final query = _query;
    // Two loads for the same words can overlap (a retry, a quiet reload), so
    // the query alone does not say which answer is the newest.
    final request = ++_loadRequest;
    bool isLatest() => mounted && request == _loadRequest && query == _query;
    try {
      // Sold-out matches come last, marked Sold out.
      final listings = await _listingService.fetchListings(query: query, includeUnavailable: true);
      // A newer search may have been submitted while this one was in flight.
      if (isLatest()) {
        setState(() {
          _listings = listings;
          _loadError = null;
          _isLoading = false;
        });
      }
    } catch (error) {
      debugPrint('Search listing fetch failed: $error');
      if (mounted && pulled && isLatest()) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(tr('Could not refresh. Check your connection and try again.'))));
      }
      if (isLatest() && !quiet) {
        setState(() {
          _listings = const <SyntheticListingRecord>[];
          _loadError = tr('Could not reach the Kubo server. Try again.');
          _isLoading = false;
        });
      }
    } finally {
      // Only the newest load runs the waiting reload; an older one finishing
      // late leaves it to the load that overtook it.
      if (mounted && request == _loadRequest && _reloadPending) {
        _reloadPending = false;
        _loadListings(quiet: true);
      }
    }
  }

  String get _locationLabel => _accountLocationLabel;

  bool _withinRadius(double? latitude, double? longitude) {
    final focus = _focusLocation;
    if (focus == null) {
      return true;
    }
    if (latitude == null || longitude == null) {
      return false;
    }
    final km = const Distance().as(
      LengthUnit.Kilometer,
      LatLng(focus.latitude, focus.longitude),
      LatLng(latitude, longitude),
    );
    return km <= _radiusKm;
  }

  List<SyntheticListingRecord> get _visibleListings {
    if (_focusLocation == null) {
      return _listings;
    }
    return _listings
        .where((listing) => _withinRadius(listing.latitude, listing.longitude))
        .toList(growable: false);
  }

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
      _accountLocationLabel = selection.location.label;
      _recentLocations
        ..removeWhere((entry) => entry == selection.location)
        ..insert(0, selection.location);
      if (_recentLocations.length > 5) {
        _recentLocations.removeRange(5, _recentLocations.length);
      }
    });
  }

  void _clearLocationFilter() {
    setState(() {
      _focusLocation = null;
      _accountLocationLabel = 
        widget.initialLocationLabel.trim().isEmpty
                ? ExplorePage.defaultLocationLabel
                : widget.initialLocationLabel;
    });
  }

  // Re-runs the search for whatever is in the field.
  void _submitSearch(String value) {
    final query = value.trim();
    setState(() {
      _query = query;
      _searchController.text = query;
      _searchController.selection = TextSelection.collapsed(
        offset: query.length,
      );
    });
    _loadListings();
  }

  @override
  Widget build(BuildContext context) {
    final listings = _visibleListings;
    // The map leaves out sold-out listings, like the explore map.
    final mappable = listings.where((listing) => !listing.isSoldOut).toList(growable: false);

    // Scrolling the results down hides the bottom bar, as on the tabs.
    return HideOnScrollScope(
      child: Scaffold(
        backgroundColor: AppColors.white,
        body: SafeArea(
          child: RefreshIndicator(
            color: AppColors.green,
            onRefresh: () => _loadListings(quiet: true, pulled: true),
            child: CustomScrollView(
            // Always scrollable, so a short or empty result can still be pulled.
            physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            slivers: [
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(0, 18, 16, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.start,
                        children: [
                          const KuboBackButton(),
                          Expanded(
                            child: KuboSearchField(
                              controller: _searchController,
                              onSubmitted: _submitSearch,
                              onClear: () => _submitSearch(''),
                            ),
                          ),

                        ],
                      ),
                      const SizedBox(height: 20),
                      Padding(
                        padding: const EdgeInsets.only(left: 16),
                        // Very large text would not fit on the one line.
                        child: MediaQuery.withClampedTextScaling(
                          maxScaleFactor: 1.3,
                          child: Row(
                            children: [
                              KuboViewToggleButton(
                                assetPath: AppIcons.listView,
                                label: tr('List View'),
                                selected: _isListView,
                                onTap: () => setState(() => _isListView = true),
                              ),
                              const SizedBox(width: 14),
                              KuboViewToggleButton(
                                assetPath: AppIcons.locationDot,
                                label: tr('Map View'),
                                selected: !_isListView,
                                onTap: () => setState(() => _isListView = false),
                              ),
                              const SizedBox(width: 8),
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

                      if (_focusLocation != null)
                        Padding(
                          padding: const EdgeInsets.only(left: 16, top: 12),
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
                            onDeleted: _clearLocationFilter,
                            onPressed: _openLocationSheet,
                          ),
                        ),

                      if (_query.trim().isNotEmpty) ...[
                        const SizedBox(height: 20),
                        Padding(
                          padding: const EdgeInsets.only(left: 16),
                          child: Text(
                            tr('Results for "{query}"', {'query': _query}),
                            style: const TextStyle(
                              color: AppColors.black,
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              if (_isListView)
                if (_isLoading && listings.isEmpty)
                  const SliverPadding(
                    padding: EdgeInsets.fromLTRB(16, 18, 16, 0),
                    sliver: ListingGridSkeleton.sliver(itemCount: 4),
                  )
                else if (listings.isEmpty)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 24, 16, 0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _loadError ??
                                (_focusLocation != null
                                    ? tr('No results within {amount} km. Try a wider radius.', {'amount': _radiusKm.toStringAsFixed(0)})
                                    : tr('No listings match "{query}" yet. Try a shorter or different word.', {'query': _query})),
                            style: const TextStyle(
                              color: AppColors.gray,
                              fontSize: 14,
                              height: 1.45,
                            ),
                          ),
                          if (_loadError != null)
                            TextButton(
                              onPressed: _loadListings,
                              style: TextButton.styleFrom(foregroundColor: AppColors.green),
                              child: Text(tr('Try Again')),
                            ),
                        ],
                      ),
                    ),
                  )
                else
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 18, 16, 0),
                    sliver: SliverGrid(
                      gridDelegate: kuboListingGridDelegate(context),
                      delegate: SliverChildBuilderDelegate((context, index) {
                        return KuboListingCard(listing: listings[index]);
                      }, childCount: listings.length),
                    ),
                  )
              else ...[
                // Same map as the explore tab, minus the bagsakan toggle: a
                // produce search has nothing to say about drop-off centers.
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
                    child: ListingsMap(
                      listings: mappable,
                      focusLocation: _focusLocation,
                      radiusKm: _radiusKm,
                      minimized: _mapMinimized,
                      loadError: _loadError,
                      onToggleMinimized:
                          () => setState(() => _mapMinimized = !_mapMinimized),
                    ),
                  ),
                ),
                // Only the rows scrolled into view are built.
                SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  sliver: MapListingCards(listings: mappable, loadError: _loadError),
                ),
              ],
              const SliverToBoxAdapter(child: SizedBox(height: 20)),
            ],
            ),
          ),
        ),
        bottomNavigationBar: const KuboBottomNavigationBar.detached(),
      ),
    );
  }
}
