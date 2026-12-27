import 'dart:async';
import 'dart:io' show Platform;

import 'package:app_links/app_links.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';
import '../../shared/data/listing_service.dart';
import '../../shared/data/share_service.dart';
import '../listing/screens/listing_page.dart';
import '../login/services/auth_service.dart';
import '../profile/screens/profile_page.dart';
import '../shell/providers/app_shell_controller.dart';

/// Opens the listing or profile a tapped share link is for
/// (`https://<server>/s/<code>`, see AndroidManifest.xml), on top of the app
/// shell so Back returns to the app. A listing already on screen stays there
/// instead of opening twice.
///
/// Signed out, or before the current Terms are accepted, the link is kept
/// and the app shell opens it once someone is signed in ([openPending]), the
/// way a tapped notification is (NotificationRouter).
abstract final class ShareLinkRouter {
  static String? _pending;
  static StreamSubscription<Uri>? _links;

  /// The navigator links open in; KuboApp sets it.
  static GlobalKey<NavigatorState>? navigatorKey;

  /// Where messages go when a link opens nothing; KuboApp sets it.
  static GlobalKey<ScaffoldMessengerState>? messengerKey;

  /// The code of a link waiting for sign-in, if any.
  static String? get pendingCode => _pending;

  /// Starts taking tapped links, the one that launched the app included.
  /// Only on a phone: the link plugin has nothing behind it elsewhere (tests,
  /// desktop), where [links] can stand in for it.
  static void listen({Stream<Uri>? links}) {
    final source = links ?? (!kIsWeb && (Platform.isAndroid || Platform.isIOS) ? AppLinks().uriLinkStream : null);
    if (source == null) return;
    _links?.cancel();
    _links = source.listen(
      handle,
      onError: (Object error) => debugPrint('Share link failed: $error'),
    );
  }

  /// Opens the listing or profile [uri] is a share link for; anything else
  /// is ignored. Kept for later when nobody is signed in yet, the Terms are
  /// waiting, or the app shell is not up (the app is still starting).
  static Future<void> handle(Uri uri) async {
    final code = ShareService.codeIn(uri);
    if (code == null) return;
    _pending = code;
    final navigator = navigatorKey?.currentState;
    if (navigator == null || !AppShellController.instance.hasShell) return;
    openPending(navigator);
  }

  /// Opens the kept link, if there is one and someone is signed in with the
  /// current Terms accepted. Returns whether it is opening one.
  static bool openPending(NavigatorState navigator, {ShareService? service}) {
    final code = _pending;
    final userId = AuthService.currentUserId;
    if (code == null || userId == null || AuthService.mustAcceptLegal) return false;
    _pending = null;
    unawaited(_open(navigator, code, service ?? ShareService(), _generation, userId));
    return true;
  }

  /// Goes up on every [clearPending], so a link still loading when the user
  /// logs out never opens over the login screen.
  static int _generation = 0;

  /// Forgets a kept link, and drops one still loading (logging out on
  /// purpose does this).
  static void clearPending() {
    _pending = null;
    _generation++;
  }

  /// Whether a link that began opening for [userId] in [generation] may
  /// still show what it found: same session, Terms still accepted.
  static bool _stillCurrent(int generation, int userId) =>
      generation == _generation && AuthService.currentUserId == userId && !AuthService.mustAcceptLegal;

  static Future<void> _open(
    NavigatorState navigator,
    String code,
    ShareService service,
    int generation,
    int userId,
  ) async {
    try {
      final target = await service.resolve(code);
      final Widget page;
      switch (target.type) {
        case ShareTargetType.listing:
          if (navigator.mounted && _stillCurrent(generation, userId) && ListingPage.refreshIfOnScreen(target.id)) return;
          final listings = ListingService();
          try {
            page = ListingPage(listing: await listings.fetchListing(target.id));
          } finally {
            listings.dispose();
          }
        case ShareTargetType.profile:
          page = ProfilePage.forSeller(sellerId: target.id, sellerName: target.name ?? tr('Kubo member'));
      }
      if (!navigator.mounted || !_stillCurrent(generation, userId)) return;
      unawaited(navigator.push(MaterialPageRoute<void>(builder: (_) => page)));
    } catch (error) {
      if (!_stillCurrent(generation, userId)) return;
      // Removed, deleted, or the server could not be reached.
      final messenger = messengerKey?.currentState ?? (navigator.mounted ? ScaffoldMessenger.maybeOf(navigator.context) : null);
      messenger?.showSnackBar(SnackBar(content: Text(error.toString().replaceFirst('Exception: ', ''))));
    } finally {
      service.dispose();
    }
  }
}
