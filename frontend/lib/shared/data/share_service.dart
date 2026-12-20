import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../core/constants/api_config.dart';
import 'api_request.dart';

/// What a share link is for.
enum ShareTargetType { listing, profile }

/// What a tapped share link opens. [name] comes with a profile, to show
/// while it loads.
class ShareTarget {
  const ShareTarget({required this.type, required this.id, this.name});

  factory ShareTarget.fromJson(Map<String, dynamic> json) {
    final type = json['type'] == 'profile' ? ShareTargetType.profile : ShareTargetType.listing;
    return ShareTarget(type: type, id: (json['id'] as num).toInt(), name: json['name']?.toString());
  }

  final ShareTargetType type;
  final int id;
  final String? name;
}

/// Share links: `https://<server>/s/<code>`, with a random code the server
/// keeps for each listing and profile. The link shows a public page with a
/// preview card, and opens the app on a phone that has it.
class ShareService {
  ShareService({http.Client? client}) : _client = client ?? apiClient();

  final http.Client _client;

  String get _baseUrl => ApiConfig.baseUrl;

  /// What a code looks like (the server's share/share-code.ts).
  static final RegExp _code = RegExp(r'^[A-Za-z0-9]{10}$');

  /// The link for [code], on the server this app talks to.
  static Uri linkFor(String code) =>
      Uri.parse(ApiConfig.baseUrl).replace(path: '/s/$code', query: null, fragment: null);

  /// The code in a tapped share link, or null when [uri] is not one.
  static String? codeIn(Uri uri) {
    if (uri.scheme != 'https' && uri.scheme != 'http') return null;
    final segments = uri.pathSegments.where((segment) => segment.isNotEmpty).toList();
    if (segments.length != 2 || segments.first != 's' || !_code.hasMatch(segments.last)) return null;
    return segments.last;
  }

  /// The link to share for a listing or profile. The server makes its code
  /// the first time, and gives the same one after.
  Future<Uri> linkTo(ShareTargetType type, int id) async {
    final response = await sendRequest(
      () => _client.post(
        Uri.parse('$_baseUrl/share'),
        headers: const {'Content-Type': 'application/json'},
        body: jsonEncode({'type': type.name, 'id': id}),
      ),
    );
    final data = readData(response) as Map<String, dynamic>;
    return linkFor(data['code'].toString());
  }

  /// What the link with [code] opens. Throws with the server's message
  /// ("This listing is no longer on Kubo") when it opens nothing.
  Future<ShareTarget> resolve(String code) async {
    final response = await sendRequest(() => _client.get(Uri.parse('$_baseUrl/share/$code')));
    return ShareTarget.fromJson(readData(response) as Map<String, dynamic>);
  }

  void dispose() => _client.close();
}
