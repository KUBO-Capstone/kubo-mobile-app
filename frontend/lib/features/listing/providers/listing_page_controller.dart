import 'package:flutter/foundation.dart';

import '../../../shared/data/listing_service.dart';
import '../../../shared/data/market_service.dart';
import '../../../shared/data/message_service.dart';
import '../../../shared/data/negotiation_service.dart';
import '../../../shared/data/synthetic_records.dart';
import '../../login/services/auth_service.dart';

class ListingPageController extends ChangeNotifier {
  ListingPageController({
    required SyntheticListingRecord listing,
    ListingService? listings,
    MarketService? market,
    MessageService? messages,
    NegotiationService? negotiations,
  })  : _listing = listing,
        _listings = listings ?? ListingService(),
        _market = market ?? MarketService(),
        _messages = messages ?? MessageService(),
        _negotiations = negotiations ?? NegotiationService();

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
  final MessageService _messages;
  final NegotiationService _negotiations;

  /// The signed-in buyer's thread on this listing, which decides the offer
  /// button: Make Offer when nothing is open, Withdraw Offer while their
  /// offer waits on the seller, and so on. Null when they have none, for
  /// the seller and when signed out.
  ConversationRecord? thread;

  /// True while a withdrawal made from this page is in flight.
  bool isOfferBusy = false;

  /// Goes up with each thread lookup, so a slow answer does not replace a
  /// newer one (say, the one read after a withdrawal).
  int _threadLookup = 0;

  /// Reads [thread] again. A failure keeps what is on screen: at worst the
  /// button is behind, and the server refuses an offer or withdrawal that no
  /// longer fits, with a message that says why.
  Future<void> loadThread() async {
    final lookup = ++_threadLookup;
    final productId = _listing.productId;
    final userId = AuthService.currentUserId;
    if (productId == null || userId == null || _listing.isOwnedBy(userId)) {
      if (thread != null) {
        thread = null;
        notifyListeners();
      }
      return;
    }
    try {
      final latest = await _messages.findListingThread(productId: productId);
      if (_disposed || lookup != _threadLookup) return;
      thread = latest;
      notifyListeners();
    } catch (error) {
      debugPrint('Listing thread lookup failed: $error');
    }
  }

  /// Takes back the signed-in buyer's offer on the table. [offerId] is the
  /// one the confirm dialog showed: if another has taken its place since,
  /// the server refuses. Null when it went through, else what went wrong.
  Future<String?> withdrawOffer({int? offerId}) async {
    final negotiationId = thread?.negotiationId;
    if (negotiationId == null || isOfferBusy) return null;
    isOfferBusy = true;
    notifyListeners();
    String? error;
    try {
      await _negotiations.respond(
        negotiationId: negotiationId,
        action: NegotiationAction.withdraw,
        offerId: offerId,
      );
    } catch (failure) {
      error = failure.toString().replaceFirst('Exception: ', '');
    }
    // Either way, show what is on the table now: Make Offer again, the
    // seller's counter put back by the withdrawal, or whatever beat it.
    await loadThread();
    isOfferBusy = false;
    notifyListeners();
    return error;
  }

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
  /// any listing moves. The buyer's [thread] is read again with it. A
  /// failure keeps what is on screen.
  Future<void> refresh() async {
    await Future.wait([_refreshListing(), loadThread()]);
  }

  Future<void> _refreshListing() async {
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
    _messages.dispose();
    _negotiations.dispose();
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
