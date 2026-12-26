import 'dart:async';

import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'core/constants/app_colors.dart';
import 'core/utils/focused_field_scroller.dart';
import 'features/app_update/widgets/app_update_dialog.dart';
import 'features/chat/screens/chat_page.dart';
import 'features/chat/screens/messages_page.dart';
import 'features/explore/screens/explore_page.dart';
import 'features/login/screens/create_account_page.dart';
import 'features/login/screens/get_started_page.dart';
import 'features/login/screens/login_page.dart';
import 'features/login/services/auth_service.dart';
import 'features/market/screens/market_page.dart';
import 'features/notification/providers/notification_provider.dart';
import 'features/notification/screens/notification_page.dart';
import 'features/notification/services/notification_router.dart';
import 'features/share/share_link_router.dart';
import 'features/profile/screens/profile_page.dart';
import 'features/report/screens/report_page.dart';
import 'features/saved/providers/saved_listings_controller.dart';
import 'features/saved/screens/saved_listings_page.dart';
import 'features/search/screens/search_page.dart';
import 'features/shell/providers/app_shell_controller.dart';
import 'features/shell/screens/app_shell.dart';
import 'l10n/l10n.dart';
import 'shared/data/api_request.dart';
import 'shared/data/chat_socket.dart';
import 'shared/data/push_notifications.dart';
import 'shared/widgets/kubo_top_banner.dart';
import 'shared/widgets/tap_outside_to_unfocus.dart';

/// Status and navigation bar look for the app's white screens. Pages with an
/// app bar set their own; this covers the rest (the listing page, profiles)
/// and is what returns after the dark photo viewer closes.
const SystemUiOverlayStyle _systemBars = SystemUiOverlayStyle(
  statusBarColor: Colors.transparent,
  statusBarIconBrightness: Brightness.dark,
  statusBarBrightness: Brightness.light,
  systemNavigationBarColor: AppColors.white,
  systemNavigationBarIconBrightness: Brightness.dark,
);

/// The app's look. A function of its own so tests can draw screens with it.
ThemeData kuboTheme() {
  // Derive a shared color scheme from the brand green so every screen stays consistent.
  final colorScheme = ColorScheme.fromSeed(
    seedColor: AppColors.green,
    brightness: Brightness.light,
    primary: AppColors.green,
    secondary: AppColors.black,
    surface: AppColors.white,
  );

  return ThemeData(
    useMaterial3: true,
    colorScheme: colorScheme,
    scaffoldBackgroundColor: AppColors.white,
    // Every app bar's automatic back button is the same top-left chevron
    // as KuboBackButton, on Android as well as iOS.
    actionIconTheme: ActionIconThemeData(
      backButtonIconBuilder: (_) => const Icon(Icons.arrow_back_ios_new, size: 18, color: AppColors.black),
    ),
    // iOS pages slide in from the right and can be swiped back from the
    // left edge; Android keeps its own transition and back gesture, which
    // go through the same Navigator.maybePop as the on-screen back button.
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: <TargetPlatform, PageTransitionsBuilder>{
        TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
        TargetPlatform.android: ZoomPageTransitionsBuilder(),
      },
    ),
    // Floating snackbars sit above the bottom bar and action bars instead
    // of covering them.
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      // Clear of the "+" circle, which stands out of the bottom bar.
      insetPadding: const EdgeInsets.fromLTRB(15, 5, 15, 30),
      backgroundColor: AppColors.black,
      contentTextStyle: const TextStyle(color: AppColors.white, fontSize: 14),
      actionTextColor: AppColors.greenLight,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    ),
    textTheme: const TextTheme(
      headlineLarge: TextStyle(
        color: AppColors.black,
        fontSize: 32,
        fontWeight: FontWeight.w800,
      ),
      headlineMedium: TextStyle(
        color: AppColors.black,
        fontSize: 24,
        fontWeight: FontWeight.w700,
      ),
      bodyLarge: TextStyle(
        color: AppColors.black,
        fontSize: 16,
        height: 1.45,
      ),
      bodyMedium: TextStyle(
        color: AppColors.gray,
        fontSize: 14,
        height: 1.4,
      ),
    ),
  );
}

/// Root application widget that defines the theme and named routes for Kubo.
///
/// It also looks after the session across the app's life: it opens on the
/// shell when `main` restored a saved session, checks that session with the
/// server on launch and when the app returns to the foreground, and sends
/// the user back to the login screen if the server stops accepting it.
class KuboApp extends StatefulWidget {
  const KuboApp({super.key});

  @override
  State<KuboApp> createState() => _KuboAppState();
}

class _KuboAppState extends State<KuboApp> with WidgetsBindingObserver {
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();
  final GlobalKey<ScaffoldMessengerState> _messengerKey = GlobalKey<ScaffoldMessengerState>();
  late final StreamSubscription<void> _sessionExpired;
  late final StreamSubscription<Map<String, dynamic>> _notifications;
  late final StreamSubscription<Map<String, dynamic>> _pushTaps;

  /// Keeps the field being typed into in view on every form (see the class).
  final FocusedFieldScroller _focusedFieldScroller = FocusedFieldScroller();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _sessionExpired = ApiSession.expired.listen((_) => _handleSessionExpired());
    _notifications = ChatSocket.notifications.listen(_showNotificationBanner);
    // A tapped notification opens its screen through this navigator, or
    // after login when nobody is signed in.
    NotificationRouter.navigatorKey = _navigatorKey;
    NotificationRouter.loginRouteName = LoginPage.routeName;
    // A tapped share link opens its listing or profile the same way.
    ShareLinkRouter.navigatorKey = _navigatorKey;
    ShareLinkRouter.messengerKey = _messengerKey;
    ShareLinkRouter.listen();
    _pushTaps = PushNotifications.taps.listen(_openPush);
    AppLanguageController.instance.addListener(_handleLanguageChanged);
    _focusedFieldScroller.attach();
    // A restored session is shown at once; this swaps in the server's copy.
    if (AuthService.currentUser != null) AuthService.refreshSession();
    // A newer APK: the popup offers it once the first screen is up.
    WidgetsBinding.instance.addPostFrameCallback((_) => AppUpdatePrompt.check(_navigatorKey));
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _sessionExpired.cancel();
    _notifications.cancel();
    _pushTaps.cancel();
    AppLanguageController.instance.removeListener(_handleLanguageChanged);
    _focusedFieldScroller.detach();
    super.dispose();
  }

  // Every text on every open page and tab, then the server, so this phone's
  // notifications follow.
  void _handleLanguageChanged() {
    setState(() {});
    rebuildEverything(context as Element);
    PushNotifications.sync();
  }

  // A notification tapped outside the app: the same screen its banner or
  // its row in the list would open.
  void _openPush(Map<String, dynamic> data) {
    final target = NotificationTarget.fromPush(data);
    if (target != null) NotificationRouter.open(target);
  }

  // A notification that arrives while the app is open drops down as a
  // banner; tapping it opens what it is about. Nothing is shown for a
  // message in the thread already on screen, which shows it anyway.
  void _showNotificationBanner(Map<String, dynamic> payload) {
    final target = NotificationTarget.fromJson(payload['target']);
    final conversationId = target?.conversationId;
    if (target != null && !target.opensOrder && conversationId != null && ChatPage.isShowing(conversationId)) return;
    // The Navigator's own overlay: there is none above the Navigator, so
    // looking one up from the navigator's context would find nothing.
    final overlay = _navigatorKey.currentState?.overlay;
    final title = payload['title']?.toString() ?? '';
    final text = payload['message']?.toString() ?? '';
    final shownTo = AuthService.currentUserId;
    if (overlay == null || title.isEmpty || shownTo == null) return;
    final type = target?.type;
    KuboTopBanner.showOn(
      overlay,
      title: tr(title),
      message: title == 'New Message' ? text : trEvent(text),
      icon: switch (type) {
        NotificationTargetType.offer => Icons.local_offer_outlined,
        NotificationTargetType.order => Icons.receipt_long_outlined,
        NotificationTargetType.review => Icons.star_outline,
        _ => Icons.chat_bubble_outline,
      },
      actionLabel: target == null ? null : tr('View'),
      // Only for the account it was shown to: logout takes the banner
      // down, and this covers a tap that lands while it is going.
      onAction: target == null
          ? null
          : () {
              if (AuthService.currentUserId == shownTo) NotificationRouter.open(target);
            },
      destination: target,
      tapToAct: target != null,
    );
  }

  // Registered before MaterialApp's, so this hears Back first: while a
  // required update covers the app, Back must not pop the screens under it.
  @override
  Future<bool> didPopRoute() async => RequiredUpdateGate.blocksBack;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      AuthService.refreshSessionIfStale();
      AppUpdatePrompt.check(_navigatorKey, onlyIfStale: true);
    }
  }

  // The server refused the token (it ran out, or the account is gone): end
  // the session here too and drop every screen of it.
  void _handleSessionExpired() {
    AuthService.logout();
    SavedListingsController.instance.clear();
    KuboTopBanner.dismiss();
    _navigatorKey.currentState?.pushNamedAndRemoveUntil(LoginPage.routeName, (_) => false);
    _messengerKey.currentState
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(tr('Your session has expired. Please log in again.'))));
  }

  /// Named route map that keeps the app shell and feature screens wired together.
  @override
  // Builds the MaterialApp shell that wires the whole navigation flow together.
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: _navigatorKey,
      scaffoldMessengerKey: _messengerKey,
      debugShowCheckedModeBanner: false,
      title: 'Kubo',
      theme: kuboTheme(),
      locale: AppLanguageController.instance.value.locale,
      supportedLocales: [for (final language in AppLanguage.values) language.locale],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
        value: _systemBars,
        // An update the app cannot go on without covers every screen.
        child: RequiredUpdateGate(
          child: TapOutsideToUnfocus(child: child ?? const SizedBox.shrink()),
        ),
      ),
      routes: {
        LoginPage.routeName: (_) => const LoginPage(),
        CreateAccountPage.routeName: (_) => const CreateAccountPage(),
        GetStartedPage.routeName: (_) => const GetStartedPage(),
        AppShell.routeName: (_) => const AppShell(),
        // The tabs live in the shell; their old route names open it on them.
        ExplorePage.routeName: (_) => const AppShell(),
        SearchPage.routeName: (_) => const AppShell(initialTab: AppTab.search),
        MarketPage.routeName: (_) => const AppShell(initialTab: AppTab.market),
        ProfilePage.routeName: (_) => const AppShell(initialTab: AppTab.profile),
        NotificationPage.routeName: (_) => const NotificationPage(),
        MessagesPage.routeName: (_) => const MessagesPage(),
        SavedListingsPage.routeName: (_) => const SavedListingsPage(),
        ReportPage.routeName: (_) => const ReportPage(),
      },
      initialRoute: LoginPage.routeName,
      // Exactly one first screen: the shell for a restored session, the
      // login screen otherwise. (An initial route of '/home' would stack the
      // shell on top of the login screen, and Back would lead to it.)
      onGenerateInitialRoutes: (_) => <Route<dynamic>>[
        AuthService.currentUser != null
            ? AppShell.route()
            : MaterialPageRoute<void>(
                settings: const RouteSettings(name: LoginPage.routeName),
                builder: (_) => const LoginPage(),
              ),
      ],
    );
  }
}
