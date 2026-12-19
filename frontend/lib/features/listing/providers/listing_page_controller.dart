import 'package:flutter/foundation.dart';

import '../../../shared/data/listing_service.dart';
import '../../../shared/data/market_service.dart';
import '../../../shared/data/synthetic_records.dart';

class ListingPageController extends ChangeNotifier {
  ListingPageController({
    required SyntheticListingRecord listing,
    ListingService? listings,
    MarketService? market,
  })  : _listing = listing,
        _listings = listings ?? ListingService(),
        _market = market ?? MarketService();

  SyntheticListingRecord _listing;

  /// Set once the seller edits, archives or removes the listing from this
  /// page, so the caller knows to refresh its list when we pop.
  bool _changed = false;

  int _currentImageIndex = 0;
  bool _disposed = false;

  /// Goes up each time [_listing] is about to be set, so an answer that was
  /// asked for earlier can tell it has been overtaken.
  int _listingGeneration = 0;

  final MarketService _market;
  final ListingService _listings;

  /// Market Watch reference for this crop near the seller (their city, else
  /// province, else region); null when nothing matched (mock rows, unknown crops, server down).
  MarketReference? marketReference;

  /// Goes up with each lookup, so a slow answer for an older crop or place
  /// does not replace the current one.
  int _referenceLookup = 0;

  /// Looks up the reference price. Failures are silent: the comparison is a
  /// hint under the price, not something the page depends on.
  Future<void> loadMarketReference() async {
    final lookup = ++_referenceLookup;
    if (_listing.productId == null) return;
    MarketReference? reference;
    try {
      reference = await _market.fetchReference(
        crop: _listing.title,
        region: _listing.regionLabel,
        province: _listing.provinceLabel,
        city: _listing.locationLabel,
      );
    } catch (error) {
      debugPrint('Market reference lookup failed: $error');
    }
    if (_disposed || lookup != _referenceLookup) return;
    marketReference = reference;
    notifyListeners();
  }

  /// Shows [listing]. If its crop or place is not the one the reference price
  /// was looked up for, that price is hidden and looked up again.
  void _setListing(SyntheticListingRecord listing) {
    final before = _referenceKey(_listing);
    _listing = listing;
    if (_referenceKey(listing) != before) {
      marketReference = null;
      loadMarketReference();
    }
    notifyListeners();
  }

  static Object _referenceKey(SyntheticListingRecord listing) =>
      (listing.title, listing.regionLabel, listing.provinceLabel, listing.locationLabel);

  /// Fetches the listing again. The page opens on the copy its card already
  /// had, which can be behind: accepting an offer takes its quantity off the
  /// listing, and a listing with nothing left reads sold out. Called when
  /// the page opens, when it comes back from a chat, and whenever a deal on
  /// any listing moves. A failure keeps what is on screen.
  Future<void> refresh() async {
    final productId = _listing.productId;
    if (productId == null) return;
    final generation = ++_listingGeneration;
    try {
      final latest = await _listings.fetchListing(productId);
      // Something newer set the listing while this was in flight: a later
      // refresh, or the record a seller's edit came back with.
      if (_disposed || generation != _listingGeneration) return;
      _setListing(latest);
    } catch (error) {
      debugPrint('Listing refresh failed: $error');
    }
  }

  SyntheticListingRecord get listing => _listing;

  bool get changed => _changed;

  /// Swaps in the record returned by the server after a seller action.
  void replaceListing(SyntheticListingRecord listing) {
    // A refresh started before the edit would put the old listing back.
    _listingGeneration++;
    _changed = true;
    _setListing(listing);
  }

  /// Marks the listing as removed; the page pops right after.
  void markRemoved() {
    _changed = true;
  }

  /// The listing's photos, cover first; mock rows fall back to their asset.
  List<String> get images =>
      _listing.images.isEmpty ? <String>[_listing.imageAssetPath] : _listing.images;

  int get currentImageIndex => _currentImageIndex;

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _market.dispose();
    _listings.dispose();
    super.dispose();
  }

  void updateCurrentImage(int index) {
    if (index == _currentImageIndex) {
      return;
    }

    _currentImageIndex = index;
    notifyListeners();
  }
}
