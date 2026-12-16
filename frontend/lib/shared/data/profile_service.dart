import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';

import '../../core/constants/api_config.dart';
import '../../l10n/l10n.dart';
import 'api_request.dart';
import '../../features/login/services/auth_service.dart';

String resolveProfilePhotoUrl(String? photoPath) => resolveMediaUrl(photoPath) ?? '';

/// The two lists behind a profile's Followers and Following numbers. The
/// names match the API paths.
enum FollowListKind { followers, following }

/// One account in a Followers or Following list.
class FollowListEntry {
  const FollowListEntry({
    required this.userId,
    required this.displayName,
    required this.photoUrl,
    required this.isFollowing,
  });

  factory FollowListEntry.fromJson(Map<String, dynamic> json) {
    final name = '${json['first_name'] ?? ''} ${json['last_name'] ?? ''}'.trim();
    final photo = json['profile_photo_url']?.toString();
    return FollowListEntry(
      userId: (json['user_id'] as num).toInt(),
      displayName: name.isEmpty ? tr('Kubo member') : name,
      photoUrl: photo == null || photo.isEmpty ? '' : resolveProfilePhotoUrl(photo),
      isFollowing: json['is_following'] == true,
    );
  }

  final int userId;
  final String displayName;

  /// Ready to load; empty when the account has no photo.
  final String photoUrl;

  /// Whether the signed-in user follows this account.
  final bool isFollowing;
}

class ProfileService {
  ProfileService({http.Client? client}) : _client = client ?? apiClient();

  final http.Client _client;

  Map<String, String> get _authHeaders => {
        if (AuthService.accessToken != null)
          'Authorization': 'Bearer ${AuthService.accessToken}',
      };

  Future<Map<String, dynamic>> fetchProfile(int userId) async {
    final response = await sendRequest(
      () => _client.get(
        Uri.parse('${ApiConfig.baseUrl}/users/$userId/profile'),
        headers: _authHeaders,
      ),
    );
    return Map<String, dynamic>.from(readData(response) as Map);
  }

  /// The signed-in user follows [userId]. Answers with that profile's new
  /// `followers_count`, `following_count` and `is_following`.
  Future<Map<String, dynamic>> follow(int userId) => _setFollowing(userId, following: true);

  /// The signed-in user stops following [userId]; same answer as [follow].
  Future<Map<String, dynamic>> unfollow(int userId) => _setFollowing(userId, following: false);

  Future<Map<String, dynamic>> _setFollowing(int userId, {required bool following}) async {
    final uri = Uri.parse('${ApiConfig.baseUrl}/users/$userId/follow');
    final response = await sendRequest(
      () => following ? _client.post(uri, headers: _authHeaders) : _client.delete(uri, headers: _authHeaders),
    );
    return Map<String, dynamic>.from(readData(response) as Map);
  }

  /// Who follows [userId] ([FollowListKind.followers]) or whom they follow
  /// ([FollowListKind.following]), most recent first. Throws with the
  /// server's message when the account hides its lists from the viewer.
  Future<List<FollowListEntry>> fetchFollowList(int userId, FollowListKind kind) async {
    final response = await sendRequest(
      () => _client.get(
        Uri.parse('${ApiConfig.baseUrl}/users/$userId/${kind.name}'),
        headers: _authHeaders,
      ),
    );
    final data = readData(response);
    if (data is! List) return const [];
    return [
      for (final row in data.whereType<Map>()) FollowListEntry.fromJson(Map<String, dynamic>.from(row)),
    ];
  }

  Future<Map<String, dynamic>> updateProfile({
    required int userId,
    required String firstName,
    required String lastName,
    required String contactNumber,
    required String bio,
    required String location,
    required String businessName,
    required String businessType,
    Map<String, bool>? profilePrivacy,
    int? addressId,
    Map<String, dynamic>? address,
  }) async {
    final response = await sendRequest(
      () => _client.patch(
        Uri.parse('${ApiConfig.baseUrl}/users/$userId/profile'),
        headers: {'Content-Type': 'application/json', ..._authHeaders},
        body: jsonEncode({
          'first_name': firstName,
          'last_name': lastName,
          'contact_number': contactNumber,
          'bio': bio,
          'location': location,
          'business_name': businessName,
          'business_type': businessType,
          // Only when changing it: left out, the saved settings stay. (Sending
          // a default here is what used to turn every switch back on whenever
          // Edit Profile saved.)
          if (profilePrivacy != null) 'profile_privacy': profilePrivacy,
          if (addressId != null) 'address_id': addressId,
          if (address != null) ...address,
        }),
      ),
    );
    return Map<String, dynamic>.from(readData(response) as Map);
  }

  Future<Map<String, dynamic>> addAddress({
    required int userId,
    required Map<String, dynamic> address,
  }) async {
    final response = await sendRequest(
      () => _client.post(
        Uri.parse('${ApiConfig.baseUrl}/users/$userId/address'),
        headers: {'Content-Type': 'application/json', ..._authHeaders},
        body: jsonEncode(address),
      ),
    );
    return Map<String, dynamic>.from(readData(response) as Map);
  }

  Future<Map<String, dynamic>> choosePreferredAddress({
    required int userId,
    required int addressId,
  }) async {
    final response = await sendRequest(
      () => _client.patch(
        Uri.parse('${ApiConfig.baseUrl}/users/$userId/preferred-address'),
        headers: {'Content-Type': 'application/json', ..._authHeaders},
        body: jsonEncode({'address_id': addressId}),
      ),
    );
    return Map<String, dynamic>.from(readData(response) as Map);
  }

  Future<Map<String, dynamic>> updateAddress({
    required int userId,
    required int addressId,
    required Map<String, dynamic> address,
  }) async {
    final response = await sendRequest(
      () => _client.patch(
        Uri.parse('${ApiConfig.baseUrl}/users/$userId/address'),
        headers: {'Content-Type': 'application/json', ..._authHeaders},
        body: jsonEncode({'address_id': addressId, ...address}),
      ),
    );
    return Map<String, dynamic>.from(readData(response) as Map);
  }

  Future<Map<String, dynamic>> uploadPhoto({
    required int userId,
    required File file,
  }) async {
    final request = http.MultipartRequest(
      'POST',
      Uri.parse('${ApiConfig.baseUrl}/users/$userId/profile/photo'),
    )
      ..headers.addAll(_authHeaders)
      ..files.add(await http.MultipartFile.fromPath(
        'photo',
        file.path,
        contentType: MediaType('image', 'jpeg'),
      ));
    final response = await sendRequest(() async => http.Response.fromStream(await request.send()));
    return Map<String, dynamic>.from(readData(response) as Map);
  }

  Future<Map<String, dynamic>> deletePhoto(int userId) async {
    final response = await sendRequest(
      () => _client.delete(
        Uri.parse('${ApiConfig.baseUrl}/users/$userId/profile/photo'),
        headers: _authHeaders,
      ),
    );
    return Map<String, dynamic>.from(readData(response) as Map);
  }

  /// Changing the password signs the account out on every device; this one
  /// carries on with the new token the server sends back.
  Future<void> changePassword({
    required int userId,
    required String currentPassword,
    required String newPassword,
  }) async {
    final oldToken = ApiSession.token;
    ApiSession.retiring = oldToken;
    try {
      final response = await sendRequest(
        () => _client.patch(
          Uri.parse('${ApiConfig.baseUrl}/users/$userId/password'),
          headers: {'Content-Type': 'application/json', ..._authHeaders},
          body: jsonEncode({
            'current_password': currentPassword,
            'new_password': newPassword,
          }),
        ),
      );
      final data = readData(response);
      final token = data is Map ? data['token'] : null;
      if (token is String && token.isNotEmpty && ApiSession.token == oldToken) {
        AuthService.replaceToken(token);
      }
    } finally {
      ApiSession.finishRetiring(oldToken);
    }
  }

  /// Deletes the signed-in account for good (the server anonymizes it; see
  /// the Privacy Policy). Confirmed with [password], or for an account with
  /// no password, [typedConfirmation] = 'DELETE'. Throws with the server's
  /// message: a wrong password, or orders still in progress.
  Future<void> deleteAccount(int userId, {String? password, String? typedConfirmation}) async {
    final response = await sendRequest(
      () => _client.delete(
        Uri.parse('${ApiConfig.baseUrl}/users/$userId'),
        headers: {'Content-Type': 'application/json', ..._authHeaders},
        body: jsonEncode({
          if (password != null) 'password': password,
          if (typedConfirmation != null) 'confirm': typedConfirmation,
        }),
      ),
    );
    readData(response);
  }

  void dispose() => _client.close();
}
