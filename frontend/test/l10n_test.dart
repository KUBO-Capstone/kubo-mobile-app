import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/app.dart';
import 'package:frontend/core/utils/password_policy.dart';
import 'package:frontend/features/guide/data/guide_lessons.dart';
import 'package:frontend/features/listing/models/listing_draft.dart';
import 'package:frontend/features/login/services/auth_service.dart';
import 'package:frontend/features/notification/providers/notification_provider.dart';
import 'package:frontend/l10n/fil.dart';
import 'package:frontend/l10n/l10n.dart';
import 'package:frontend/shared/data/app_preferences.dart';
import 'package:frontend/shared/data/listing_options.dart';
import 'package:frontend/shared/data/market_service.dart';
import 'package:frontend/shared/data/negotiation_service.dart';
import 'package:frontend/shared/data/review_service.dart';
import 'package:frontend/shared/widgets/language_picker.dart';

import 'support/fake_api.dart';

void _useFilipino() => AppLanguageController.instance.value = AppLanguage.filipino;

/// Every text written straight into a `tr(...)` call in lib/, with its file.
Map<String, String> _textsInCode() {
  final texts = <String, String>{};
  final call = RegExp(r'\btr\(\s*');
  final piece = RegExp(r'''\s*(?:'((?:[^'\\]|\\.)*)'|"((?:[^"\\]|\\.)*)")''');
  for (final file in Directory('lib').listSync(recursive: true).whereType<File>()) {
    if (!file.path.endsWith('.dart') || file.path.contains('l10n')) continue;
    final code = file.readAsStringSync();
    for (final start in call.allMatches(code)) {
      // Long texts are written as several strings in a row.
      final text = StringBuffer();
      var at = start.end;
      for (var next = piece.matchAsPrefix(code, at); next != null; next = piece.matchAsPrefix(code, at)) {
        text.write(next[1] ?? next[2]);
        at = next.end;
      }
      final plain = '$text';
      if (plain.isEmpty || plain.contains(RegExp(r'(?<!\\)\$'))) continue;
      texts[plain.replaceAllMapped(RegExp(r'\\(.)'), (m) => m[1] == 'n' ? '\n' : m[1]!)] = file.path;
    }
  }
  return texts;
}

/// Texts kept in lists and enums, which reach `tr` through a variable.
Iterable<String> get _textsInLists => [
      for (final option in [
        ...ListingOptions.categories,
        ...ListingOptions.qualityGrades,
        ...ListingOptions.farmingMethods,
        ...ListingOptions.units,
      ]) ...[option.label, if (option.description != null) option.description!],
      for (final template in DescriptionTemplate.values) template.label,
      for (final reason in DeclineReason.values) reason.label,
      for (final tag in [...ReviewTags.aboutSeller, ...ReviewTags.aboutBuyer]) tag.label,
      ...ratingLabels.values,
      for (final filter in NotificationFilter.values) filter.label,
      for (final group in MarketGroup.values) group.label,
      for (final rule in PasswordPolicy.rules) rule.label,
      for (final title in ['New Message', 'New Offer', 'Offer Update', 'Order Update', 'Delivered', 'New Review']) title,
    ];

/// The guide's lessons reach `tr` through their fields.
Iterable<String> get _guideTexts => [
      for (final group in guideGroups) ...[
        group.title,
        for (final lesson in group.lessons) ...[lesson.title, ...lesson.steps, lesson.tip, lesson.screenLabel],
      ],
    ];

List<String> _placeholders(String text) => [for (final m in RegExp(r'\{(\w+)\}').allMatches(text)) m[1]!]..sort();

void main() {
  group('every text has its Filipino', () {
    test('in the code', () {
      final texts = _textsInCode();
      expect(texts.length, greaterThan(900), reason: 'the search through lib/ still works');
      final missing = [for (final MapEntry(:key, :value) in texts.entries) if (!filipino.containsKey(key)) '$value: $key'];
      expect(missing, isEmpty, reason: 'add these to lib/l10n/fil.dart');
    });

    test('in lists, enums and the guide', () {
      expect([..._textsInLists, ..._guideTexts].where((text) => !filipino.containsKey(text)), isEmpty);
    });

    test('and none is left over from a text that is gone', () {
      final used = {..._textsInCode().keys, ..._textsInLists, ..._guideTexts};
      // Reach tr() as a variable or a default value.
      const others = {
        'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday', //
        'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun',
        'Retail', 'Wholesale', 'Farmgate', 'retail', 'wholesale', 'farmgate',
        'What you changed on this screen has not been saved.', 'More options',
      };
      expect(filipino.keys.where((text) => !used.contains(text) && !others.contains(text)), isEmpty);
    });

    test('with the same placeholders and outer spaces', () {
      for (final texts in [filipino, serverFilipino, eventFilipino]) {
        for (final MapEntry(key: english, value: translated) in texts.entries) {
          expect(translated.trim(), isNotEmpty, reason: english);
          // Filipino has no plural "s".
          final expected = _placeholders(english)..removeWhere((name) => name == 's' || name == 's2');
          expect(_placeholders(translated), expected, reason: english);
          expect(translated.startsWith(' '), english.startsWith(' '), reason: english);
          expect(translated.endsWith(' '), english.endsWith(' '), reason: english);
        }
      }
    });
  });

  test('the guide marks the same number of words in bold in Filipino', () {
    for (final text in _guideTexts) {
      expect('**'.allMatches(filipino[text]!).length, '**'.allMatches(text).length, reason: text);
    }
  });

  group('what the server wrote', () {
    test('stays as it came in English', () {
      expect(trServer('Offer not found'), 'Offer not found');
      expect(trEvent('Sent a photo'), 'Sent a photo');
    });

    test('is translated with its names and numbers kept', () {
      _useFilipino();
      expect(trServer('Wrong password. Try again, or tap Forgot password.'), 'Mali ang password. Subukan ulit, o i-tap ang Nakalimutan ang password.');
      expect(trServer('Only 12.50 kg available'), '12.50 kg lang ang available');
      expect(trServer('This order is already delivered'), 'Ang order na ito ay natanggap na');
      expect(
        trServer('New password must have at least 8 characters, a number and a special character (e.g. ! @ # \$)'),
        'Kailangan ng bagong password ng hindi bababa sa 8 character, isang numero at isang espesyal na character (hal. ! @ # \$)',
      );
      expect(trServer('Password must have a number'), 'Kailangan ng password ng isang numero');
    });

    test('an answer nobody translated shows as it came', () {
      _useFilipino();
      expect(trServer('The moon and the stars are down'), 'The moon and the stars are down');
    });

    test('offer, order and review lines', () {
      _useFilipino();
      expect(
        trEvent('Offered PHP 60/kg x 5 kg, pickup at malolos kubo bagsakan center'),
        'Nag-alok ng PHP 60/kg x 5 kg, pickup sa malolos kubo bagsakan center',
      );
      expect(trEvent('Countered PHP 60/kg x 5 kg, lalamove delivery'), 'Nag-counter-offer ng PHP 60/kg x 5 kg, lalamove delivery');
      expect(
        trEvent('Declined the offer of PHP 60/kg x 5 kg (Price too low)'),
        'Tinanggihan ang alok na PHP 60/kg x 5 kg (Masyadong mababa ang presyo)',
      );
      expect(
        trEvent('Withdrew the counter-offer of PHP 70/kg x 5 kg. The previous offer of PHP 60/kg x 5 kg is back on the table.'),
        'Binawi ang counter-offer na PHP 70/kg x 5 kg. Balik sa naunang alok na PHP 60/kg x 5 kg.',
      );
      expect(
        trEvent('Order #12 handed to Lalamove (tracking AB 1) · 2 photos on the order'),
        'Naibigay na ang Order #12 sa Lalamove (tracking AB 1) · 2 larawan sa order',
      );
      expect(trEvent('Maria rated you 5 stars: "Fresh and on time"'), 'Binigyan ka ni Maria ng 5 bituin: "Fresh and on time"');
    });

    test('a typed message is not touched', () {
      _useFilipino();
      for (final typed in ['Hello, is this still available?', 'free delivery', 'Price too low', 'Pickup at 5 PM']) {
        expect(trEvent(typed), typed);
      }
    });
  });

  group('the choice', () {
    test('is kept on this phone', () async {
      final kept = MemoryPreferences();
      AppPreferences.instance = kept;
      AppLanguageController.instance.choose(AppLanguage.filipino);
      expect(kept.values[AppPreferences.language], 'fil');

      AppLanguageController.instance.value = AppLanguage.english;
      await AppLanguageController.instance.restore();
      expect(AppLanguageController.instance.value, AppLanguage.filipino);
    });

    testWidgets('changes the open screen at once and keeps what was typed', (tester) async {
      AuthService.currentUser = null;
      await FakeApi().run(() async {
        await tester.pumpWidget(const KuboApp());
        await tester.pump(const Duration(seconds: 1));
        await tester.ensureVisible(find.text('Continue with Email'));
        await tester.tap(find.text('Continue with Email'));
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        await tester.enterText(find.byType(TextField).first, 'ana@example.com');

        AppLanguageController.instance.choose(AppLanguage.filipino);
        await tester.pump();
        await tester.pump();
        expect(find.text('Nakalimutan ang password?'), findsOneWidget);
        expect(find.text('Forgot password?'), findsNothing);
        expect(find.text('ana@example.com'), findsOneWidget);

        AppLanguageController.instance.choose(AppLanguage.english);
        await tester.pump();
        await tester.pump();
        expect(find.text('Forgot password?'), findsOneWidget);
      });
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 10));
    });

    testWidgets('can be made on the login page', (tester) async {
      AuthService.currentUser = null;
      await FakeApi().run(() async {
        await tester.pumpWidget(const KuboApp());
        await tester.pump(const Duration(seconds: 1));
        await tester.tap(find.text('Filipino'));
        await tester.pump();
        await tester.pump();
        expect(find.text('Magpatuloy gamit ang Email'), findsOneWidget);
        await tester.tap(find.text('English'));
        await tester.pump();
        await tester.pump();
        expect(find.text('Continue with Email'), findsOneWidget);
      });
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 10));
    });

    testWidgets('is made in a sheet that names each language in itself', (tester) async {
      await tester.pumpWidget(MaterialApp(
        home: Builder(builder: (context) => TextButton(onPressed: () => showLanguageSheet(context), child: const Text('open'))),
      ));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.text('English'), findsOneWidget);
      await tester.tap(find.text('Filipino'));
      await tester.pumpAndSettle();
      expect(AppLanguageController.instance.value, AppLanguage.filipino);
      expect(find.text('English'), findsNothing);
    });
  });
}
