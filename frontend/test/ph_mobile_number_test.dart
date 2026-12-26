import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/core/utils/ph_mobile_number.dart';
import 'package:frontend/features/login/screens/get_started_page.dart';
import 'package:frontend/features/login/services/auth_service.dart';
import 'package:frontend/features/profile/screens/edit_profile_page.dart';
import 'package:frontend/shared/data/session_store.dart';
import 'package:philippines_rpcmb/philippines_rpcmb.dart';

import 'support/fake_api.dart';

String _typed(String text, {String before = ''}) => const PhMobileNumberFormatter()
    .formatEditUpdate(
      TextEditingValue(text: before, selection: TextSelection.collapsed(offset: before.length)),
      TextEditingValue(text: text, selection: TextSelection.collapsed(offset: text.length)),
    )
    .text;

/// The sign-up field that shows [hint].
Finder _field(String hint) => find.ancestor(of: find.text(hint), matching: find.byType(TextField));

const _wrongNumber = 'Enter a 10-digit mobile number that starts with 9, e.g. 9171234567.';

void main() {
  group('PhMobileNumber', () {
    test('reads a number however it was written', () {
      for (final written in ['9171234567', '09171234567', '639171234567', '+639171234567', '+63 917 123 4567', '+63 0917 123 4567']) {
        expect(PhMobileNumber.isValid(written), isTrue, reason: written);
        expect(PhMobileNumber.international(written), '+639171234567', reason: written);
      }
    });

    test('refuses anything but 10 digits that start with 9', () {
      for (final written in ['', '12', '+6312', '917123456', '0917123456', '91712345678', '8171234567']) {
        expect(PhMobileNumber.isValid(written), isFalse, reason: written);
      }
    });
  });

  group('the field', () {
    test('holds only the 10 digits after +63', () {
      expect(_typed('0'), '');
      expect(_typed('917 abc-1'), '9171');
      expect(_typed('+639171234567'), '9171234567', reason: 'pasted');
      expect(_typed('09171234567'), '9171234567', reason: 'pasted');
      expect(_typed('91712345678', before: '9171234567'), '9171234567', reason: 'an eleventh digit');
    });

    test('keeps the cursor in place when a digit is refused', () {
      final result = const PhMobileNumberFormatter().formatEditUpdate(
        const TextEditingValue(text: '917123', selection: TextSelection.collapsed(offset: 3)),
        const TextEditingValue(text: '917x123', selection: TextSelection.collapsed(offset: 4)),
      );
      expect(result.text, '917123');
      expect(result.selection, const TextSelection.collapsed(offset: 3));
    });
  });

  testWidgets('sign-up stops at a 2-digit number and sends a full one with +63', (tester) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    AuthService.store = MemorySessionStore();
    // Refused by the server, so the form stays open after it is sent.
    final api = FakeApi({'POST /auth/register': (_) => throw Exception('stop here')});
    await api.run(() async {
      await tester.pumpWidget(const MaterialApp(home: GetStartedPage()));
      expect(find.text('+63 '), findsOneWidget);
      final prefix = find.ancestor(of: find.text('+63 '), matching: find.byType(AnimatedOpacity));
      expect(tester.widget<AnimatedOpacity>(prefix.first).opacity, 1, reason: 'shown before anything is typed');

      await tester.enterText(_field('Write your first name here'), 'Juan');
      await tester.enterText(_field('Write your last name here'), 'Santos');
      await tester.enterText(_field('you@example.com'), 'juan@example.com');
      await tester.enterText(_field('Choose a password'), 'Password1!');
      await tester.enterText(_field('Type the same password again'), 'Password1!');
      await tester.enterText(_field('9XXXXXXXXX'), '91');
      await tester.enterText(_field('e.g. 1000'), '1000');
      final ncr = philippineRegions.firstWhere((region) => region.id == 'NCR');
      tester.widget<DropdownButtonFormField<Region>>(find.byType(DropdownButtonFormField<Region>)).onChanged!(ncr);
      await tester.pump();
      tester
          .widget<DropdownButtonFormField<Municipality>>(find.byType(DropdownButtonFormField<Municipality>))
          .onChanged!(ncr.provinces.first.municipalities.first);
      await tester.pump();
      await tester.tap(find.byType(Checkbox));
      await tester.pump();

      final create = find.widgetWithText(ElevatedButton, 'Create Account');
      await tester.tap(create);
      await tester.pumpAndSettle();
      expect(find.text(_wrongNumber), findsOneWidget);
      expect(api.requests, isEmpty);

      await tester.enterText(_field('9XXXXXXXXX'), '09171234567');
      await tester.pump();
      expect(find.text(_wrongNumber), findsNothing);
      await tester.tap(create);
      await tester.pumpAndSettle();
      expect(jsonDecode(api.requests.single.body)['contact_number'], '+639171234567');
    });
  });

  testWidgets('Edit Profile shows a saved number without its 0, after +63', (tester) async {
    final user = <String, dynamic>{'user_id': 7, 'first_name': 'Juan', 'last_name': 'Santos', 'contact_number': '09171234567'};
    await FakeApi({'GET /users/7': (_) => user}).run(() async {
      await tester.pumpWidget(MaterialApp(home: EditProfilePage(user: user)));
      await tester.pumpAndSettle();
      expect(find.text('9171234567'), findsOneWidget);
      expect(find.text('+63 '), findsOneWidget);
    });
  });
}
