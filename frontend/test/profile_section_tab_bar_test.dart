import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/app.dart' show kuboTheme;
import 'package:frontend/features/profile/providers/profile_page_controller.dart';
import 'package:frontend/features/profile/widgets/profile_section_tab_bar.dart';
import 'package:frontend/l10n/l10n.dart';

// The profile tabs are sized by their labels, so the gaps between labels
// are even: in Filipino "Mga Listing" and "Mga Review" used to touch while
// "Tungkol" and "Na-save" sat far apart.

const _english = ['Listings', 'Reviews', 'About', 'Saved', 'Orders'];

Future<void> _show(WidgetTester tester, double width, {double textScale = 1, bool ownProfile = true}) async {
  tester.view.physicalSize = Size(width, 800);
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await tester.pumpWidget(
    MaterialApp(
      theme: kuboTheme(),
      home: Scaffold(
        body: Align(
          alignment: Alignment.topCenter,
          child: ProfileSectionTabBar(
            selectedSection: ProfileSection.listings,
            showSavedTab: ownProfile,
            showOrdersTab: ownProfile,
            onSectionSelected: (_) {},
          ),
        ),
      ),
    ),
  );
}

/// The space between each label and the next, left to right.
List<double> _gaps(WidgetTester tester, List<String> labels) {
  final rects = [for (final label in labels) tester.getRect(find.text(label))];
  return [for (var i = 1; i < rects.length; i++) rects[i].left - rects[i - 1].right];
}

void main() {
  setUpAll(() async {
    // The test font is square; measure with the Roboto Android draws.
    final fonts = '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts';
    final roboto = FontLoader('Roboto');
    for (final weight in ['Regular', 'Medium', 'Bold', 'Black']) {
      roboto.addFont(File('$fonts/Roboto-$weight.ttf').readAsBytes().then(ByteData.sublistView));
    }
    await roboto.load();
  });
  tearDown(() => AppLanguageController.instance.value = AppLanguage.english);

  for (final language in AppLanguage.values) {
    for (final width in [360.0, 411.0]) {
      testWidgets('the gaps between labels are even in ${language.label}, $width wide', (tester) async {
        AppLanguageController.instance.value = language;
        await _show(tester, width);
        final labels = [for (final label in _english) tr(label)];
        final gaps = _gaps(tester, labels);
        // Filipino on a 360-wide phone is the tightest: about 6 each.
        expect(gaps.reduce((a, b) => a < b ? a : b), greaterThan(5), reason: '$gaps');
        expect(gaps.reduce((a, b) => a > b ? a : b) - gaps.reduce((a, b) => a < b ? a : b), lessThan(1), reason: '$gaps');
        // Each label sits on one line.
        for (final label in labels) {
          expect(tester.getSize(find.text(label)).height, lessThan(24), reason: label);
        }
      });
    }
  }

  testWidgets('three tabs on someone else\'s profile are even too', (tester) async {
    AppLanguageController.instance.value = AppLanguage.filipino;
    await _show(tester, 360, ownProfile: false);
    final gaps = _gaps(tester, [tr('Listings'), tr('Reviews'), tr('About')]);
    expect(gaps.reduce((a, b) => a > b ? a : b) - gaps.reduce((a, b) => a < b ? a : b), lessThan(1), reason: '$gaps');
  });

  testWidgets('the selected tab\'s line spans its tab, which the label is centred in', (tester) async {
    AppLanguageController.instance.value = AppLanguage.filipino;
    await _show(tester, 411);
    final label = tester.getRect(find.text(tr('Listings')));
    final tab = tester.getRect(find.ancestor(of: find.text(tr('Listings')), matching: find.byType(InkWell)));
    expect(tab.left, 0);
    expect((label.center.dx - tab.center.dx).abs(), lessThan(0.5));
  });

  testWidgets('with text too large to fit, the tabs share the row and nothing overflows', (tester) async {
    AppLanguageController.instance.value = AppLanguage.filipino;
    await _show(tester, 320, textScale: 2);
    expect(tester.takeException(), isNull);
    final widths = [
      for (final label in _english)
        tester.getSize(find.ancestor(of: find.text(tr(label)), matching: find.byType(InkWell))).width,
    ];
    expect(widths.toSet().length, 1, reason: 'equal shares: $widths');
  });
}
