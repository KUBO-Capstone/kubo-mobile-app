import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/shared/widgets/kubo_hide_on_scroll.dart';

// Bars hidden by scrolling down come back when the page is at the top
// again, even when it got there because the list shrank rather than scrolled.
void main() {
  testWidgets('a list that shrinks back to the top brings the bars back', (tester) async {
    final controller = HideOnScrollController();
    addTearDown(controller.dispose);
    final count = ValueNotifier<int>(60);
    addTearDown(count.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: HideOnScrollScope(
            controller: controller,
            child: ValueListenableBuilder<int>(
              valueListenable: count,
              builder: (_, n, __) => ListView(
                children: [for (var i = 0; i < n; i++) SizedBox(height: 60, child: Text('Row $i'))],
              ),
            ),
          ),
        ),
      ),
    );

    await tester.drag(find.byType(ListView), const Offset(0, -600));
    await tester.pumpAndSettle();
    expect(controller.value, isFalse, reason: 'scrolling down hides the bars');

    // A search leaves two rows: the list no longer scrolls and sits at the top.
    count.value = 2;
    await tester.pumpAndSettle();
    expect(controller.value, isTrue);
  });
}
