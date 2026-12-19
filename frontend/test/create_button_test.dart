import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/features/shell/providers/app_shell_controller.dart';
import 'package:frontend/shared/widgets/kubo_bottom_navigation_bar.dart';
import 'package:frontend/shared/widgets/kubo_hide_on_scroll.dart';

// The "+" stands out of the top of the bottom bar, over the page.
void main() {
  late int created;
  late int pageTaps;
  late HideOnScrollController bars;

  Future<void> pumpBar(WidgetTester tester, {double inset = 0}) async {
    created = pageTaps = 0;
    bars = HideOnScrollController();
    addTearDown(bars.dispose);
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context).copyWith(padding: EdgeInsets.only(bottom: inset)),
          child: HideOnScrollScope(
            controller: bars,
            child: Scaffold(
              body: GestureDetector(behavior: HitTestBehavior.opaque, onTap: () => pageTaps++, child: const SizedBox.expand()),
              bottomNavigationBar: KuboBottomNavigationBar(
                currentTab: AppTab.home,
                onTabSelected: (_) {},
                onCreatePressed: () => created++,
              ),
            ),
          ),
        ),
      ),
    ));
  }

  final bar = find.byType(KuboBottomNavigationBar);
  final plus = find.byIcon(Icons.add_rounded);

  testWidgets('works on the part above the bar too', (tester) async {
    await pumpBar(tester);
    final top = tester.getTopLeft(bar).dy;
    expect(tester.getSize(bar).height, 80);
    await tester.tapAt(Offset(400, top - 12));
    expect(created, 1);
    await tester.tapAt(Offset(400, top + 20));
    expect(created, 2);
    expect(pageTaps, 0);
  });

  testWidgets('leaves the page beside it tappable', (tester) async {
    await pumpBar(tester);
    final top = tester.getTopLeft(bar).dy;
    await tester.tapAt(Offset(300, top - 12));
    await tester.tapAt(Offset(40, top - 2));
    expect(pageTaps, 2);
    expect(created, 0);
  });

  testWidgets('goes away with the bar, down to the gesture area', (tester) async {
    await pumpBar(tester, inset: 24);
    expect(tester.getSize(bar).height, 104);
    bars.hide();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 130));
    expect(tester.takeException(), isNull);
    await tester.pumpAndSettle();
    expect(tester.getSize(bar).height, 24);
    await tester.tapAt(Offset(400, tester.getTopLeft(bar).dy - 12));
    expect(created, 0);
    expect(pageTaps, 1);
    bars.show();
    await tester.pumpAndSettle();
    await tester.tap(plus);
    expect(created, 1);
  });
}
