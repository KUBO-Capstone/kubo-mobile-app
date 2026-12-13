import 'package:flutter/material.dart';

import '../../chat/screens/chat_page.dart';
import '../../login/services/auth_service.dart';
import '../../orders/screens/order_page.dart';
import '../providers/notification_provider.dart';

/// Opens the screen a notification is about: a chat message its thread, an
/// offer the thread whose card at the top carries it, an order update or a
/// review the order. Used by the notifications list, the in-app banner and
/// (once push is set up) a tapped push notification, so they all land in
/// the same place.
///
/// Signed out, the target is kept and the login screen shown; the app shell
/// opens it once someone signs in ([openPending]).
abstract final class NotificationRouter {
  static NotificationTarget? _pending;

  /// The navigator for [open] when no context is to hand (a push tap);
  /// KuboApp sets it.
  static GlobalKey<NavigatorState>? navigatorKey;

  /// The login route's name, so a signed-out tap can be sent there without
  /// this file importing the login screens.
  static String loginRouteName = '/';

  /// A target waiting for sign-in, if any.
  static NotificationTarget? get pending => _pending;

  /// Opens [target]'s screen on top of whatever is showing. Signed out, it
  /// is kept for after login and the login screen comes up instead.
  static Future<void> open(NotificationTarget target, {NavigatorState? navigator}) async {
    final nav = navigator ?? navigatorKey?.currentState;
    if (nav == null) {
      _pending = target;
      return;
    }
    if (AuthService.currentUserId == null) {
      _pending = target;
      await nav.pushNamedAndRemoveUntil(loginRouteName, (_) => false);
      return;
    }
    // The app shows only the Terms screen until they are accepted; the
    // shell opens the target after that.
    if (AuthService.mustAcceptLegal) {
      _pending = target;
      return;
    }
    // Tapping a banner for the thread already open does nothing.
    final conversationId = target.conversationId;
    if (!target.opensOrder && conversationId != null && ChatPage.isShowing(conversationId)) return;
    await nav.push(_routeFor(target));
  }

  /// Opens the target kept by a signed-out [open], once there is a session
  /// that has accepted the current Terms.
  /// Returns whether there was one to open.
  static bool openPending(NavigatorState navigator) {
    final target = _pending;
    if (target == null || AuthService.currentUserId == null || AuthService.mustAcceptLegal) return false;
    _pending = null;
    navigator.push(_routeFor(target));
    return true;
  }

  /// Forgets a kept target (logging out on purpose drops it).
  static void clearPending() => _pending = null;

  static Route<void> _routeFor(NotificationTarget target) {
    final orderId = target.orderId;
    if (target.opensOrder && orderId != null) {
      return MaterialPageRoute<void>(builder: (_) => OrderPage(orderId: orderId));
    }
    return MaterialPageRoute<void>(builder: (_) => ChatPage(conversationId: target.conversationId!));
  }
}
