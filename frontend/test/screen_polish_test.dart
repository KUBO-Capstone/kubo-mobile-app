import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/core/constants/app_colors.dart';
import 'package:frontend/features/explore/screens/explore_page.dart';
import 'package:frontend/features/legal/screens/legal_update_page.dart';
import 'package:frontend/features/listing/widgets/market_reference_line.dart';
import 'package:frontend/features/login/screens/email_login_page.dart';
import 'package:frontend/features/profile/screens/edit_profile_page.dart';
import 'package:frontend/shared/data/market_service.dart';
import 'package:frontend/shared/widgets/kubo_page_app_bar.dart';

import 'support/fake_api.dart';

// Layout details of single screens: where buttons and icons sit.
void main() {
  Future<void> useScreen(WidgetTester tester, Size size) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  testWidgets('the market line under a price keeps its chevron right after the text', (tester) async {
    await useScreen(tester, const Size(360, 640));
    const reference = MarketReference(
      productId: 1,
      name: 'Rice (well-milled)',
      unit: 'kg',
      price: 52.49,
      areaLevel: 'province',
      areaName: 'Cavite',
      source: 'psa_openstat',
    );
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: Padding(
          padding: EdgeInsets.all(20),
          child: MarketReferenceLine(reference: reference, askingPrice: 50, unit: 'kg'),
        ),
      ),
    ));

    final text = find.textContaining('Market avg', findRichText: true);
    final chevron = find.byIcon(Icons.chevron_right);
    // Part of the text itself, so it follows the last word when it wraps.
    expect(find.descendant(of: text, matching: chevron), findsOneWidget);
    final textBox = tester.getRect(text);
    final chevronBox = tester.getRect(chevron);
    expect(textBox.height, greaterThan(20), reason: 'the line wraps at this width');
    expect(chevronBox.bottom, lessThanOrEqualTo(textBox.bottom + 1));
    expect(chevronBox.top, greaterThan(textBox.top + 10), reason: 'on the last line, not the first');
  });

  testWidgets('leaving Edit Profile with changes offers Discard and Keep Editing side by side', (tester) async {
    await useScreen(tester, const Size(412, 915));
    final api = FakeApi({'GET /users/7/profile': (_) => {'user_id': 7, 'first_name': 'Ana', 'last_name': 'Reyes'}});
    await api.run(() async {
      await tester.pumpWidget(MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                  builder: (_) => const EditProfilePage(user: {'user_id': 7, 'first_name': 'Ana', 'last_name': 'Reyes'}),
                )),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'Ana'), 'Anna');
      // Redraws the page, so it knows there is something unsaved.
      await tester.pump();
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
    });

    final dialog = find.byType(AlertDialog);
    expect(dialog, findsOneWidget);
    expect(find.descendant(of: dialog, matching: find.text('Save Changes')), findsNothing);
    final discard = tester.getRect(find.byKey(const Key('edit-profile-discard')));
    final keepEditing = tester.getRect(find.byKey(const Key('edit-profile-keep-editing')));
    expect(discard.center.dy, keepEditing.center.dy, reason: 'one row');
    expect(discard.right, lessThan(keepEditing.left));

    await tester.tap(find.byKey(const Key('edit-profile-keep-editing')));
    await tester.pumpAndSettle();
    expect(find.byType(EditProfilePage), findsOneWidget);

    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('edit-profile-discard')));
    await tester.pumpAndSettle();
    expect(find.byType(EditProfilePage), findsNothing);
  });

  testWidgets('the Terms screen sits in the middle of a tall phone, and scrolls on a small one', (tester) async {
    final api = FakeApi({'GET /legal': (_) => {'version': '2026-12-12', 'documents': <dynamic>[]}});

    await useScreen(tester, const Size(412, 915));
    await api.run(() async {
      await tester.pumpWidget(const MaterialApp(home: LegalUpdatePage()));
      await tester.pumpAndSettle();
    });
    final top = tester.getRect(find.byIcon(Icons.verified_user_outlined)).top;
    final bottom = tester.getRect(find.byKey(const Key('legal-update-delete'))).bottom;
    expect((top - (915 - bottom)).abs(), lessThan(2), reason: 'as much space above as below');

    await useScreen(tester, const Size(320, 480));
    await api.run(() async {
      await tester.pumpWidget(const MaterialApp(home: LegalUpdatePage()));
      await tester.pumpAndSettle();
    });
    expect(tester.takeException(), isNull);
    await tester.scrollUntilVisible(find.byKey(const Key('legal-update-delete')), 100);
    expect(find.byKey(const Key('legal-update-delete')), findsOneWidget);
  });

  testWidgets('the Explore menu is as high as the screen, with its entries clear of the system bars', (tester) async {
    await useScreen(tester, const Size(412, 915));
    tester.view.padding = const FakeViewPadding(top: 40, bottom: 24);
    final scaffold = GlobalKey<ScaffoldState>();
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(key: scaffold, drawer: const ExploreDrawer(), body: const SizedBox.expand()),
    ));
    scaffold.currentState!.openDrawer();
    await tester.pumpAndSettle();

    expect(tester.getRect(find.byType(Drawer)).top, 0);
    expect(tester.getRect(find.byType(Drawer)).bottom, 915);
    final title = tester.getRect(find.text('Explore Menu')).top;
    expect(title, greaterThanOrEqualTo(40));
    // Nothing inside is pushed down a second time.
    expect(title, lessThan(40 + 16 + 50));
    expect(tester.getRect(find.text('Log Out')).bottom, lessThanOrEqualTo(915 - 24));

    // White, and so is the whole strip behind the clock and battery: only
    // the page below it is dimmed.
    expect(tester.widget<Drawer>(find.byType(Drawer)).backgroundColor, AppColors.white);
    final strip = find.byKey(const Key('explore-menu-status-bar'));
    expect(tester.getRect(strip), const Rect.fromLTRB(0, 0, 412, 40));
    expect(tester.widget<ColoredBox>(strip).color, AppColors.white);

    // Closing: there until the menu is gone, so the strip never flashes dark.
    scaffold.currentState!.closeDrawer();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(Drawer), findsOneWidget);
    expect(strip, findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.byType(Drawer), findsNothing);
    expect(strip, findsNothing);
  });

  testWidgets('Continue with Email has the same header as the other pages', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const EmailLoginPage())),
          child: const Text('open'),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.byType(KuboPageAppBar), findsOneWidget);
    expect(find.text('CONTINUE WITH EMAIL'), findsOneWidget);
    expect(find.byTooltip('Back'), findsOneWidget);
  });
}
