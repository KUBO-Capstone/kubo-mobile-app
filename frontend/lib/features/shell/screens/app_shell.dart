import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../shared/data/push_notifications.dart';
import '../../../shared/widgets/kubo_bottom_navigation_bar.dart';
import '../../../shared/widgets/kubo_hide_on_scroll.dart';
import '../../explore/screens/explore_page.dart';
import '../../guide/screens/guide_page.dart';
import '../../legal/screens/legal_update_page.dart';
import '../../login/services/auth_service.dart';
import '../../market/screens/market_page.dart';
import '../../notification/services/notification_router.dart';
import '../../share/share_link_router.dart';
import '../../profile/screens/profile_page.dart';
import '../../search/screens/search_page.dart';
import '../providers/app_shell_controller.dart';

/// The signed-in app: the four tabs under one persistent bottom bar.
///
/// Tabs are built the first time they are opened and then kept alive, so
/// switching back to one keeps its scroll position, filters and loaded data
/// instead of rebuilding and refetching it. Pages opened from a tab (a
/// listing, a chat, another user's profile) are pushed above the shell.
class AppShell extends StatefulWidget {
  const AppShell({
    super.key,
    this.initialTab = AppTab.home,
    this.initialLocationLabel = ExplorePage.defaultLocationLabel,
  });

  static const routeName = '/home';

  /// Where sign-in and sign-up land. Use with `pushAndRemoveUntil` so Back
  /// cannot return to the login screens.
  static Route<void> route({
    AppTab initialTab = AppTab.home,
    String initialLocationLabel = ExplorePage.defaultLocationLabel,
  }) {
    return MaterialPageRoute<void>(
      settings: const RouteSettings(name: routeName),
      builder: (_) => AppShell(initialTab: initialTab, initialLocationLabel: initialLocationLabel),
    );
  }

  final AppTab initialTab;

  /// Location from onboarding, shown in the home and search headers.
  final String initialLocationLabel;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  final AppShellController _controller = AppShellController.instance;
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();

  /// Hides the bottom bar (and Home's view toggles) while a tab scrolls down.
  final HideOnScrollController _bars = HideOnScrollController();

  /// Pages of the tabs opened so far; the rest are not built until first
  /// visited. Reusing the same widget means a rebuild of the shell (every
  /// push above it rebuilds it) does not rebuild every tab.
  final Map<AppTab, Widget> _pages = <AppTab, Widget>{};
  Route<dynamic>? _route;

  /// Whether the Terms screen was showing, to open a kept notification
  /// once it goes away.
  bool _legalGateShown = AuthService.mustAcceptLegal;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_handleTabChanged);
    AuthService.currentUserListenable.addListener(_handleUserChanged);
    // Every sign-in lands here: a notification or share link tapped while
    // signed out opens now, on top of the shell, so Back from it returns to
    // the app. Not over the Terms screen (openPending waits for acceptance).
    _openPendingNotification();
  }

  void _openPendingNotification() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final navigator = Navigator.of(context);
      // Both, if both are waiting: the link ends up on top.
      final openedNotification = NotificationRouter.openPending(navigator);
      final openedLink = ShareLinkRouter.openPending(navigator);
      if (!openedNotification && !openedLink) _welcome();
    });
  }

  // The first time on this phone: how Kubo works, then whether it may send
  // notifications. Neither over the Terms screen, which comes first, nor
  // over the chat or order a notification just opened.
  Future<void> _welcome() async {
    if (AuthService.currentUserId == null || AuthService.mustAcceptLegal) return;
    await GuidePage.showOnce(Navigator.of(context));
    if (mounted) await PushNotifications.askOnce();
  }

  void _handleUserChanged() {
    final gated = AuthService.mustAcceptLegal;
    if (_legalGateShown && !gated) _openPendingNotification();
    _legalGateShown = gated;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route != null && route != _route) {
      _route = route;
      _controller.attach(route, _scaffoldKey, widget.initialTab);
    }
  }

  @override
  void dispose() {
    _controller.removeListener(_handleTabChanged);
    AuthService.currentUserListenable.removeListener(_handleUserChanged);
    _controller.detach(_route);
    _bars.dispose();
    super.dispose();
  }

  @override
  void reassemble() {
    super.reassemble();
    // Hot reload: rebuild the cached pages so edits to _buildTab show up.
    for (final tab in _pages.keys.toList()) {
      _pages[tab] = _buildTab(tab);
    }
  }

  void _handleTabChanged() {
    // A field focused on the tab being left would keep the keyboard up.
    FocusManager.instance.primaryFocus?.unfocus();
    // The bars hidden by scrolling one tab come back on the next, which may
    // not scroll at all.
    _bars.show();
    setState(() {});
  }

  Widget _buildTab(AppTab tab) {
    switch (tab) {
      case AppTab.home:
        return ExplorePage(initialLocationLabel: widget.initialLocationLabel);
      case AppTab.search:
        return SearchPage(initialLocationLabel: widget.initialLocationLabel);
      case AppTab.market:
        return const MarketPage();
      case AppTab.profile:
        return ProfilePage(initialLocationLabel: widget.initialLocationLabel, isTabRoot: true);
    }
  }

  // Until the account has accepted the current Terms and Privacy Policy
  // (the server's needs_legal_acceptance, on every sign-in and session
  // check), the app shows only the page that asks for it. A restored
  // session the server has not answered for yet counts as not accepted
  // (AuthService.mustAcceptLegal); signed out, the shell shows as before.
  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Map<String, dynamic>?>(
      valueListenable: AuthService.currentUserListenable,
      builder: (context, user, _) => AuthService.mustAcceptLegal ? const LegalUpdatePage() : _buildShell(context),
    );
  }

  Widget _buildShell(BuildContext context) {
    final current = _controller.current;
    _pages.putIfAbsent(current, () => _buildTab(current));
    return PopScope(
      // Back from another tab goes Home first; only Home leaves the app.
      canPop: current == AppTab.home,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _controller.select(AppTab.home);
      },
      child: HideOnScrollScope(
        controller: _bars,
        child: Scaffold(
          key: _scaffoldKey,
          backgroundColor: AppColors.white,
          drawer: const ExploreDrawer(),
          drawerEnableOpenDragGesture: current == AppTab.home,
          body: IndexedStack(
            index: current.index,
            children: [
              for (final tab in AppTab.values)
                _TabSlot(
                  isActive: tab == current,
                  child: _pages[tab] ?? const SizedBox.shrink(),
                ),
            ],
          ),
          bottomNavigationBar: KuboBottomNavigationBar(
            currentTab: current,
            onTabSelected: _controller.select,
            onCreatePressed: () => _controller.createListing(context),
          ),
        ),
      ),
    );
  }
}

/// Keeps a hidden tab alive but idle: no animations ticking, no hero flights
/// (two tabs can show the same photo), and no focus.
class _TabSlot extends StatelessWidget {
  const _TabSlot({required this.isActive, required this.child});

  final bool isActive;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return HeroMode(
      enabled: isActive,
      child: TickerMode(
        enabled: isActive,
        child: ExcludeFocus(excluding: !isActive, child: child),
      ),
    );
  }
}
