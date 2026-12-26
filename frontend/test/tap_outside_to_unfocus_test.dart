import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/app.dart';
import 'package:frontend/features/chat/widgets/chat_input_bar.dart';
import 'package:frontend/features/login/services/auth_service.dart';
import 'package:frontend/shared/widgets/kubo_search_field.dart';
import 'package:frontend/shared/widgets/tap_outside_to_unfocus.dart';

import 'support/fake_api.dart';

/// Whether the keyboard is up, i.e. a text field is being typed into.
bool _typing(WidgetTester tester) => tester.testTextInput.isVisible;

Future<void> _open(WidgetTester tester, Widget body) => tester.pumpWidget(MaterialApp(
      builder: (_, child) => TapOutsideToUnfocus(child: child!),
      home: Scaffold(body: body),
    ));

void main() {
  testWidgets('a tap on an empty part of the screen closes the keyboard', (tester) async {
    await _open(tester, const Column(children: [TextField(), SizedBox(height: 200), Text('below')]));
    await tester.tap(find.byType(TextField));
    await tester.pump();
    expect(_typing(tester), isTrue);

    await tester.tapAt(const Offset(400, 500));
    await tester.pump();
    expect(_typing(tester), isFalse);
  });

  testWidgets('a button tapped while typing is pressed, and the keyboard closes', (tester) async {
    var pressed = 0;
    await _open(tester, Column(children: [const TextField(), TextButton(onPressed: () => pressed++, child: const Text('Save'))]));
    await tester.tap(find.byType(TextField));
    await tester.pump();
    await tester.tap(find.text('Save'));
    await tester.pump();
    expect(pressed, 1);
    expect(_typing(tester), isFalse);
  });

  testWidgets('scrolling the form keeps the keyboard', (tester) async {
    await _open(tester, ListView(children: const [TextField(), SizedBox(height: 2000)]));
    await tester.tap(find.byType(TextField));
    await tester.pump();
    await tester.dragFrom(const Offset(400, 500), const Offset(0, -40));
    await tester.pump();
    expect(_typing(tester), isTrue);
  });

  testWidgets('tapping another field moves to it', (tester) async {
    final first = FocusNode();
    final second = FocusNode();
    addTearDown(first.dispose);
    addTearDown(second.dispose);
    await _open(tester, Column(children: [TextField(focusNode: first), TextField(focusNode: second)]));
    await tester.tap(find.byType(TextField).first);
    await tester.pump();
    await tester.tap(find.byType(TextField).last);
    await tester.pump();
    expect(first.hasFocus, isFalse);
    expect(second.hasFocus, isTrue);
    expect(_typing(tester), isTrue);
  });

  testWidgets('works in a bottom sheet too, without closing it', (tester) async {
    await _open(
      tester,
      Builder(
        builder: (context) => TextButton(
          onPressed: () => showModalBottomSheet<void>(
            context: context,
            builder: (_) => const SizedBox(height: 300, child: Column(children: [TextField(), Text('Offer')])),
          ),
          child: const Text('open'),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(TextField));
    await tester.pump();
    expect(_typing(tester), isTrue);
    await tester.tap(find.text('Offer'));
    await tester.pumpAndSettle();
    expect(_typing(tester), isFalse);
    expect(find.text('Offer'), findsOneWidget);
  });

  testWidgets('Send in a chat keeps the keyboard; the thread above closes it', (tester) async {
    final controller = TextEditingController();
    addTearDown(controller.dispose);
    var sent = 0;
    await _open(
      tester,
      Column(children: [
        const Expanded(child: Center(child: Text('Hello'))),
        ChatInputBar(controller: controller, onSend: () => sent++, sending: false),
      ]),
    );
    await tester.tap(find.byType(TextField));
    await tester.enterText(find.byType(TextField), 'Is this still available?');
    await tester.pump();
    await tester.tap(find.byTooltip('Send'));
    await tester.pump();
    expect(sent, 1);
    expect(_typing(tester), isTrue);

    await tester.tap(find.text('Hello'));
    await tester.pump();
    expect(_typing(tester), isFalse);
  });

  testWidgets('Clear in a search bar keeps the keyboard', (tester) async {
    final controller = TextEditingController();
    addTearDown(controller.dispose);
    await _open(
      tester,
      Center(child: KuboSearchField(controller: controller, onSubmitted: (_) {}, onClear: controller.clear)),
    );
    await tester.tap(find.byType(TextField));
    await tester.enterText(find.byType(TextField), 'sitaw');
    await tester.pump();
    await tester.tap(find.byIcon(Icons.close));
    await tester.pump();
    expect(controller.text, isEmpty);
    expect(_typing(tester), isTrue);
  });

  testWidgets('is on for the whole app', (tester) async {
    AuthService.currentUser = null;
    await FakeApi().run(() async {
      await tester.pumpWidget(const KuboApp());
      await tester.pump(const Duration(seconds: 1));
      await tester.ensureVisible(find.text('Continue with Email'));
      await tester.tap(find.text('Continue with Email'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.byType(TextField).first);
      await tester.pump();
      expect(_typing(tester), isTrue);
      await tester.tap(find.text('Welcome back'));
      await tester.pump();
      expect(_typing(tester), isFalse);
    });
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
  });
}
