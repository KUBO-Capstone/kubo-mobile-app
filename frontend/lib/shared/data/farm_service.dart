import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../core/constants/api_config.dart';
import 'api_request.dart';

/// Where a farm stands with Kubo's checks (`farmer_profiles.verification_status`).
/// Only a verified farm puts the farmer's listings at its pin on the map;
/// until then they show at the farmer's town.
enum FarmStatus { pending, verified, rejected }

/// The signed-in farmer's own farm, from `GET /api/users/:id/farm-address`.
/// Nobody else is ever sent this: others see only the farm's town, and the
/// pin once the farm is verified.
class FarmAddress {
  const FarmAddress({
    required this.region,
    required this.province,
    required this.city,
    required this.barangay,
    required this.zipCode,
    required this.latitude,
    required this.longitude,
    this.streetDetails = '',
    this.landmark = '',
    this.status = FarmStatus.pending,
  });

  factory FarmAddress.fromJson(Map<String, dynamic> json) {
    return FarmAddress(
      region: json['region']?.toString() ?? '',
      province: json['province']?.toString() ?? '',
      city: json['city_municipality']?.toString() ?? '',
      barangay: json['barangay']?.toString() ?? '',
      zipCode: json['zip_code']?.toString() ?? '',
      streetDetails: json['street_details']?.toString() ?? '',
      landmark: json['landmark']?.toString() ?? '',
      latitude: (json['latitude'] as num?)?.toDouble(),
      longitude: (json['longitude'] as num?)?.toDouble(),
      status: switch (json['verification_status']) {
        'verified' => FarmStatus.verified,
        'rejected' => FarmStatus.rejected,
        _ => FarmStatus.pending,
      },
    );
  }

  /// Spelled as the address lists spell them ("REGION III", "BULACAN",
  /// "MALOLOS CITY"); [province] is empty for NCR.
  final String region;
  final String province;
  final String city;
  final String barangay;
  final String zipCode;
  final String streetDetails;
  final String landmark;

  /// The farm's pin. Null only for a farm saved before the app asked for one.
  final double? latitude;
  final double? longitude;

  final FarmStatus status;

  bool get hasPin => latitude != null && longitude != null;

  /// The body `PUT /api/users/:id/farm-address` takes.
  Map<String, dynamic> toJson() => {
        'region': region,
        'province': province,
        'city_municipality': city,
        'barangay': barangay,
        'zip_code': zipCode,
        'street_details': streetDetails.trim().isEmpty ? null : streetDetails.trim(),
        'landmark': landmark.trim().isEmpty ? null : landmark.trim(),
        'latitude': latitude,
        'longitude': longitude,
      };
}

/// HTTP client for the signed-in account's farm.
class FarmService {
  FarmService({http.Client? client}) : _client = client ?? apiClient();

  final http.Client _client;
  String get _baseUrl => ApiConfig.baseUrl;

  /// [userId]'s farm, or null when they have not added one. Only the
  /// signed-in account's own farm can be read.
  Future<FarmAddress?> fetch(int userId) async {
    final response = await sendRequest(() => _client.get(Uri.parse('$_baseUrl/users/$userId/farm-address')));
    final data = readData(response);
    return data is Map<String, dynamic> ? FarmAddress.fromJson(data) : null;
  }

  /// Adds or moves the farm and answers with it as saved. A new or moved
  /// farm goes back to [FarmStatus.pending]; saving it unchanged keeps its
  /// status.
  Future<FarmAddress> save({required int userId, required FarmAddress farm}) async {
    final response = await sendRequest(
      () => _client.put(
        Uri.parse('$_baseUrl/users/$userId/farm-address'),
        headers: const {'Content-Type': 'application/json'},
        body: jsonEncode(farm.toJson()),
      ),
    );
    return FarmAddress.fromJson(readData(response) as Map<String, dynamic>);
  }

  void dispose() => _client.close();
}
