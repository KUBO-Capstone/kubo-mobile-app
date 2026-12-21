import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';

import '../../core/constants/api_config.dart';
import 'api_request.dart';
import 'listing_options.dart';
import 'synthetic_records.dart';

/// Everything the create / edit form sends for one listing.
class ListingSubmission {
  const ListingSubmission({
    required this.cropName,
    required this.category,
    required this.price,
    required this.quantity,
    required this.unit,
    required this.description,
    required this.qualityGrade,
    required this.farmingMethod,
    required this.harvestDate,
    required this.isPreorder,
    required this.allowsMeetup,
    required this.allowsDelivery,
    this.allowsFarmPickup = false,
    required this.images,
  });

  final String cropName;
  final String category;
  final double price;
  final double quantity;
  final String unit;
  final String description;
  final String qualityGrade;
  final String farmingMethod;
  final DateTime? harvestDate;
  final bool isPreorder;
  final bool allowsMeetup;
  final bool allowsDelivery;

  /// Pickup at the seller's farm; only on with a verified farm.
  final bool allowsFarmPickup;

  /// Server paths or URLs from [ListingService.uploadImages], cover first.
  final List<String> images;

  Map<String, dynamic> toJson() => {
        'crop_name': cropName,
        'category': category,
        'base_price': price,
        'available_quantity': quantity,
        'unit_measurement': unit,
        'description': description,
        'quality_grade': qualityGrade,
        'farming_method': farmingMethod,
        'harvest_date': harvestDate == null ? null : toApiDate(harvestDate!),
        'is_preorder': isPreorder,
        'allows_meetup': allowsMeetup,
        'allows_delivery': allowsDelivery,
        'allows_farm_pickup': allowsFarmPickup,
        'images': images,
      };
}

/// What a search suggestion points at.
enum SuggestionType {
  /// A listing title; the default for anything unrecognised.
  listing,

  /// A town with listings in it.
  place,

  /// A seller with listings up.
  seller;

  static SuggestionType parse(String? raw) => SuggestionType.values.firstWhere(
        (type) => type.name == raw,
        orElse: () => SuggestionType.listing,
      );
}

/// One line of search help from `GET /api/products/suggestions`. Every
/// suggestion comes from listings that are up right now, so searching for
/// [text] always finds something.
class ListingSuggestion {
  const ListingSuggestion({
    required this.text,
    required this.type,
    this.listingCount = 1,
    this.imageUrl,
  });

  factory ListingSuggestion.fromJson(Map<String, dynamic> json) {
    return ListingSuggestion(
      text: json['text']?.toString() ?? '',
      type: SuggestionType.parse(json['type']?.toString()),
      listingCount: (json['listing_count'] as num?)?.toInt() ?? 1,
      imageUrl: resolveMediaUrl(json['image']?.toString()),
    );
  }

  /// What tapping the suggestion searches for.
  final String text;
  final SuggestionType type;

  /// How many listings the search will find.
  final int listingCount;

  /// Cover photo of the newest matching listing; only listing rows have one.
  final String? imageUrl;
}

/// One page of the explore feed ([ListingService.fetchFeedPage]).
class ListingFeedPage {
  const ListingFeedPage({required this.listings, required this.nextCursor, this.rows = const []});

  /// Listings asked for per page: enough to fill a phone screen twice.
  static const int size = 20;

  final List<SyntheticListingRecord> listings;

  /// Asks for the page after this one; null when this was the last. A
  /// server that does not page answers without one, so the feed ends there.
  final String? nextCursor;

  /// The JSON the listings came from, for the feed cache.
  final List<Map<String, dynamic>> rows;
}

class ListingService {
  ListingService({http.Client? client}) : _client = client ?? apiClient();

  String get _baseUrl => ApiConfig.baseUrl;
  final http.Client _client;

  /// Search help. With [query], what matches the text typed so far (listing
  /// titles, towns, sellers); without, the most listed produce.
  Future<List<ListingSuggestion>> fetchSuggestions({String query = '', int? limit}) async {
    final queryParameters = <String, String>{
      if (query.trim().isNotEmpty) 'q': query.trim(),
      if (limit != null) 'limit': '$limit',
    };
    final uri = Uri.parse('$_baseUrl/products/suggestions').replace(
      queryParameters: queryParameters.isEmpty ? null : queryParameters,
    );
    final response = await sendRequest(() => _client.get(uri));
    return (readData(response) as List<dynamic>)
        .whereType<Map<String, dynamic>>()
        .map(ListingSuggestion.fromJson)
        .where((suggestion) => suggestion.text.isNotEmpty)
        .toList(growable: false);
  }

  /// [includeUnavailable] also returns sold-out listings, after the ones
  /// still for sale.
  Future<List<SyntheticListingRecord>> fetchListings({
    String query = '',
    int? sellerId,
    bool includeUnavailable = false,
  }) async {
    final queryParameters = <String, String>{};
    if (query.trim().isNotEmpty) queryParameters['q'] = query.trim();
    if (sellerId != null) queryParameters['seller_id'] = '$sellerId';
    if (includeUnavailable) queryParameters['include_unavailable'] = 'true';
    final uri = Uri.parse('$_baseUrl/products').replace(
      queryParameters: queryParameters.isEmpty ? null : queryParameters,
    );
    final response = await sendRequest(() => _client.get(uri));
    return (readData(response) as List<dynamic>)
        .whereType<Map<String, dynamic>>()
        .map(SyntheticListingRecord.fromJson)
        .toList(growable: false);
  }

  /// One page of the explore feed, newest first with sold-out listings
  /// last, already narrowed by [region] (a chip such as "Region III") or
  /// [near] (within a radius of a point). [cursor] is the
  /// [ListingFeedPage.nextCursor] of the page before; null for the first.
  Future<ListingFeedPage> fetchFeedPage({
    String? cursor,
    int limit = ListingFeedPage.size,
    String? region,
    ({double latitude, double longitude, double radiusKm})? near,
  }) async {
    final uri = Uri.parse('$_baseUrl/products').replace(queryParameters: {
      'limit': '$limit',
      if (cursor != null) 'cursor': cursor,
      if (region != null && region != 'All') 'region': region,
      if (near != null) ...{
        'lat': '${near.latitude}',
        'lng': '${near.longitude}',
        'radius_km': '${near.radiusKm}',
      },
    });
    final response = await sendRequest(() => _client.get(uri));
    checkResponse(response);
    final body = jsonDecode(response.body) as Map<String, dynamic>;
    final rows = (body['data'] as List<dynamic>).whereType<Map<String, dynamic>>().toList(growable: false);
    return ListingFeedPage(
      listings: rows.map(SyntheticListingRecord.fromJson).toList(growable: false),
      nextCursor: body['next_cursor'] as String?,
      rows: rows,
    );
  }

  /// Other listings up for sale that are like [productId] (same crop or
  /// category, nearby, similar price), most alike first. The server does
  /// the ranking: backend/src/services/similar-listings.ts.
  Future<List<SyntheticListingRecord>> fetchSimilar(int productId, {int limit = 10}) async {
    final uri = Uri.parse('$_baseUrl/products/$productId/similar').replace(queryParameters: {'limit': '$limit'});
    final response = await sendRequest(() => _client.get(uri));
    return (readData(response) as List<dynamic>)
        .whereType<Map<String, dynamic>>()
        .map(SyntheticListingRecord.fromJson)
        .toList(growable: false);
  }

  /// One listing by id, whatever its status (the chat header links to it
  /// even after it is sold out).
  Future<SyntheticListingRecord> fetchListing(int productId) async {
    final response = await sendRequest(() => _client.get(Uri.parse('$_baseUrl/products/$productId')));
    return SyntheticListingRecord.fromJson(readData(response) as Map<String, dynamic>);
  }

  /// Stores photos for a listing about to be saved and returns their
  /// server paths, in the same order, for [ListingSubmission.images].
  Future<List<String>> uploadImages(List<File> files) async {
    if (files.isEmpty) return const <String>[];
    final request = http.MultipartRequest('POST', Uri.parse('$_baseUrl/products/images'));
    for (final file in files) {
      final extension = file.path.split('.').last.toLowerCase();
      final subtype = switch (extension) {
        'png' => 'png',
        'webp' => 'webp',
        _ => 'jpeg',
      };
      request.files.add(
        await http.MultipartFile.fromPath('images', file.path, contentType: MediaType('image', subtype)),
      );
    }
    // Photos take longer than the usual JSON round trip on rural data.
    final response = await sendRequest(
      () async => http.Response.fromStream(await _client.send(request)),
      timeout: const Duration(seconds: 90),
    );
    final data = readData(response) as Map<String, dynamic>;
    return (data['images'] as List<dynamic>).whereType<String>().toList(growable: false);
  }

  /// Lists produce as the signed-in user.
  Future<SyntheticListingRecord> createListing(ListingSubmission listing) async {
    final response = await sendRequest(
      () => _client.post(
        Uri.parse('$_baseUrl/products'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(listing.toJson()),
      ),
    );
    return SyntheticListingRecord.fromJson(readData(response) as Map<String, dynamic>);
  }

  /// Seller edits the whole listing, photos included.
  ///
  /// [quantityWhenOpened] is the stock the form started with. Stock moves
  /// while the form is open (accepting an offer takes its quantity off the
  /// listing), so the quantity is only sent when the seller changed it;
  /// otherwise saving a new price would put back stock that has been sold.
  Future<SyntheticListingRecord> updateListing({
    required int productId,
    required ListingSubmission listing,
    double? quantityWhenOpened,
  }) {
    final body = listing.toJson();
    if (quantityWhenOpened != null && listing.quantity == quantityWhenOpened) {
      body.remove('available_quantity');
    }
    return _patch(productId, body);
  }

  /// Marks the listing sold out ([soldOut] true) or available again.
  Future<SyntheticListingRecord> setSoldOut({
    required int productId,
    required bool soldOut,
  }) {
    return _patch(productId, {
      'status': soldOut ? 'out of stock' : 'available',
    });
  }

  /// Removes the listing from every view. The backend delists rather than
  /// deletes so buyers' past offers on it still resolve.
  Future<void> removeListing({required int productId}) async {
    final response = await sendRequest(
      () => _client.delete(Uri.parse('$_baseUrl/products/$productId')),
    );
    checkResponse(response);
  }

  Future<SyntheticListingRecord> _patch(int productId, Map<String, dynamic> body) async {
    final response = await sendRequest(
      () => _client.patch(
        Uri.parse('$_baseUrl/products/$productId'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(body),
      ),
    );
    return SyntheticListingRecord.fromJson(readData(response) as Map<String, dynamic>);
  }

  void dispose() => _client.close();
}