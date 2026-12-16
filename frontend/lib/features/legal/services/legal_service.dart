import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../../core/constants/api_config.dart';
import '../../../l10n/l10n.dart';
import '../../../shared/data/api_request.dart';

/// The Terms of Service, Privacy Policy and account-deletion page. The
/// server holds the only copy (backend/legal) and also publishes them as web
/// pages at `/legal/<slug>`; the app draws them from blocks.
enum LegalDoc {
  terms('terms'),
  privacy('privacy'),
  accountDeletion('account-deletion');

  const LegalDoc(this.slug);

  final String slug;
}

/// A run of text, bold or not.
class LegalInline {
  const LegalInline(this.text, {this.bold = false});

  final String text;
  final bool bold;
}

/// One heading, paragraph or list item.
class LegalBlock {
  const LegalBlock({required this.type, required this.content, this.number});

  factory LegalBlock.fromJson(Map<String, dynamic> json) => LegalBlock(
        type: json['type'] as String,
        number: (json['number'] as num?)?.toInt(),
        content: [
          for (final part in (json['content'] as List).cast<Map<String, dynamic>>())
            LegalInline(part['text'] as String, bold: part['bold'] == true),
        ],
      );

  /// 'h1', 'h2', 'p', 'li' (bullet) or 'ol' (numbered, with [number]).
  final String type;
  final List<LegalInline> content;
  final int? number;
}

class LegalDocument {
  const LegalDocument({required this.title, required this.version, required this.blocks});

  factory LegalDocument.fromJson(Map<String, dynamic> json) => LegalDocument(
        title: json['title'] as String,
        version: json['version'] as String,
        blocks: [for (final block in (json['blocks'] as List).cast<Map<String, dynamic>>()) LegalBlock.fromJson(block)],
      );

  final String title;
  final String version;
  final List<LegalBlock> blocks;
}

/// The documents changed after the agreement was shown: the user has to
/// read and accept the new version.
class LegalVersionChangedException implements Exception {
  const LegalVersionChangedException(this.message);

  final String message;

  @override
  String toString() => message;
}

class LegalService {
  LegalService({http.Client? client}) : _client = client ?? apiClient();

  final http.Client _client;

  Future<LegalDocument> fetch(LegalDoc doc) async {
    final response = await sendRequest(() => _client.get(Uri.parse('${ApiConfig.baseUrl}/legal/${doc.slug}')));
    return LegalDocument.fromJson(Map<String, dynamic>.from(readData(response) as Map));
  }

  /// The version the user would be agreeing to now.
  Future<String> currentVersion() async {
    final response = await sendRequest(() => _client.get(Uri.parse('${ApiConfig.baseUrl}/legal')));
    return (readData(response) as Map)['version'] as String;
  }

  /// Records that the signed-in user accepts [version], the one they were
  /// shown. Throws [LegalVersionChangedException] if the documents changed
  /// since, and with the server's message for anything else.
  Future<void> accept(String version) async {
    final response = await sendRequest(
      () => _client.post(
        Uri.parse('${ApiConfig.baseUrl}/legal/accept'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'version': version}),
      ),
    );
    if (response.statusCode == 409) {
      throw LegalVersionChangedException(
        tr('The Terms or Privacy Policy were just updated. Please read them again, then tick the box to accept.'),
      );
    }
    readData(response);
  }

  void dispose() => _client.close();
}
