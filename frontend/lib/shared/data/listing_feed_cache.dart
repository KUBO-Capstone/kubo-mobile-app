import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'listing_service.dart';
import 'synthetic_records.dart';

/// The explore feed's first page as last fetched, kept on the phone so
/// Home shows listings the moment it opens, while the fresh page loads
/// behind them (stale-while-revalidate). Only the unfiltered first page is
/// kept; it is replaced each time that page is fetched.
///
/// Photo links in it may have expired by the next launch; those cards show
/// their placeholder until the fresh page brings new links, a moment later.
abstract class ListingFeedCache {
  /// The app's cache. A file in the app's cache folder (the OS may clear it,
  /// which only costs the instant start); nothing at all under
  /// `flutter test`, so one test's feed never leaks into the next.
  static ListingFeedCache instance = Platform.environment.containsKey('FLUTTER_TEST')
      ? MemoryListingFeedCache(enabled: false)
      : FileListingFeedCache(File('${Directory.systemTemp.path}/kubo_feed_first_page.json'));

  /// Older than this is not shown at all: it would be too far from the truth.
  static const Duration maxAge = Duration(days: 7);

  Future<ListingFeedPage?> read();
  Future<void> write(ListingFeedPage page);
}

/// Encodes a page the way [ListingFeedCache]s store it.
String encodeFeedPage(ListingFeedPage page, {DateTime? savedAt}) => jsonEncode({
      'saved_at': (savedAt ?? DateTime.now()).toUtc().toIso8601String(),
      'next_cursor': page.nextCursor,
      'rows': page.rows,
    });

/// The page in [stored], or null when it is unreadable or too old.
ListingFeedPage? decodeFeedPage(String stored, {DateTime? now}) {
  try {
    final json = jsonDecode(stored) as Map<String, dynamic>;
    final savedAt = DateTime.parse(json['saved_at'] as String);
    if ((now ?? DateTime.now()).difference(savedAt) > ListingFeedCache.maxAge) return null;
    final rows = (json['rows'] as List<dynamic>).whereType<Map<String, dynamic>>().toList(growable: false);
    return ListingFeedPage(
      listings: rows.map(SyntheticListingRecord.fromJson).toList(growable: false),
      nextCursor: json['next_cursor'] as String?,
      rows: rows,
    );
  } catch (error) {
    debugPrint('Feed cache unreadable: $error');
    return null;
  }
}

class FileListingFeedCache implements ListingFeedCache {
  FileListingFeedCache(this.file);

  final File file;

  @override
  Future<ListingFeedPage?> read() async {
    try {
      if (!await file.exists()) return null;
      return decodeFeedPage(await file.readAsString());
    } catch (error) {
      debugPrint('Feed cache read failed: $error');
      return null;
    }
  }

  @override
  Future<void> write(ListingFeedPage page) async {
    try {
      // Written whole then renamed, so a crash mid-write never leaves half a file.
      final temp = File('${file.path}.tmp');
      await temp.writeAsString(encodeFeedPage(page), flush: true);
      await temp.rename(file.path);
    } catch (error) {
      debugPrint('Feed cache write failed: $error');
    }
  }
}

/// Keeps the page in memory; tests use it, and it stands in for the file
/// cache under `flutter test` with [enabled] false.
class MemoryListingFeedCache implements ListingFeedCache {
  MemoryListingFeedCache({this.enabled = true});

  final bool enabled;
  String? stored;

  @override
  Future<ListingFeedPage?> read() async {
    final value = stored;
    return enabled && value != null ? decodeFeedPage(value) : null;
  }

  @override
  Future<void> write(ListingFeedPage page) async {
    if (enabled) stored = encodeFeedPage(page);
  }
}
