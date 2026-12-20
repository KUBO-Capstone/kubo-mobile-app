import 'package:flutter/material.dart';

import '../../../l10n/l10n.dart';
import '../../../shared/widgets/kubo_top_banner.dart';
import '../../notification/services/notification_router.dart';
import '../../saved/providers/saved_listings_controller.dart';
import '../../share/share_link_router.dart';
import '../screens/login_page.dart';
import '../services/auth_service.dart';

/// Asks first, then ends the session and drops the whole navigator stack, so
/// no screen of the old account stays mounted behind the login page. Used by
/// Account settings and the explore menu.
Future<void> confirmAndLogOut(BuildContext context) async {
  final navigator = Navigator.of(context, rootNavigator: true);
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(tr('Log out?')),
      content: Text(tr('You will need to sign in again to make offers or message sellers.')),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: Text(tr('Cancel')),
        ),
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(true),
          style: TextButton.styleFrom(foregroundColor: Colors.red.shade700),
          child: Text(tr('Log Out')),
        ),
      ],
    ),
  );
  if (confirmed != true || !navigator.mounted) return;
  endSessionAndShowLogin(navigator);
}

/// Signs out on this device without asking, drops everything kept for the
/// account, and opens the login screen: after the user confirmed logging
/// out, deleted their account, or declined updated Terms.
void endSessionAndShowLogin(NavigatorState navigator) {
  AuthService.logout();
  SavedListingsController.instance.clear();
  // A notification tapped for the old account must not open for the next,
  // nor a share link.
  NotificationRouter.clearPending();
  ShareLinkRouter.clearPending();
  KuboTopBanner.dismiss();
  navigator.pushNamedAndRemoveUntil(LoginPage.routeName, (_) => false);
}
