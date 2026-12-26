import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../l10n/l10n.dart';
import '../../../shared/data/app_preferences.dart';
import '../../../shared/widgets/kubo_back_button.dart';
import '../../../shared/widgets/language_picker.dart';
import '../../login/services/auth_service.dart';
import '../data/guide_lessons.dart';
import '../widgets/guide_phone.dart';

/// Help and Guide: how to use Kubo, in short lessons for sellers and buyers,
/// laid out like the Guide page of the Kubo site. A list of the lessons, then
/// one lesson at a time with its steps, a tip and a picture of the screen.
/// Shown once to each account after it signs in on this device, and
/// again any time from the Explore menu and Account Settings.
class GuidePage extends StatefulWidget {
  const GuidePage({super.key});

  static Route<void> route() => MaterialPageRoute<void>(fullscreenDialog: true, builder: (_) => const GuidePage());

  /// Opens the guide if the signed-in account has not seen it on this
  /// device, and waits until it is closed.
  static Future<void> showOnce(NavigatorState navigator) async {
    final userId = AuthService.currentUserId;
    if (userId == null) return;
    final key = AppPreferences.guideSeen(userId);
    if (!await AppPreferences.instance.isUnset(key)) return;
    if (!navigator.mounted || AuthService.currentUserId != userId) return;
    // Seen as soon as it opens, so closing the app on it is enough to skip it.
    await AppPreferences.instance.write(key, 'yes');
    if (navigator.mounted) await navigator.push(route());
  }

  @override
  State<GuidePage> createState() => _GuidePageState();
}

/// A lesson with its place in its group, for "Selling, lesson 2 of 5".
typedef _Entry = ({GuideGroup group, int number, GuideLesson lesson});

final List<_Entry> _entries = [
  for (final group in guideGroups)
    for (final (index, lesson) in group.lessons.indexed) (group: group, number: index + 1, lesson: lesson),
];

const _greenSoft = Color(0xFFE3EFE6);
const _tipBackground = Color(0xFFFBEECB);
const _tipText = Color(0xFF553B00);

class _GuidePageState extends State<GuidePage> {
  PageController? _pages;

  /// The lesson being read; null on the list of lessons.
  int? _open;

  @override
  void dispose() {
    _pages?.dispose();
    super.dispose();
  }

  // A fresh controller each time, so a lesson opens without sliding past the
  // ones before it.
  void _read(int? lesson) {
    final old = _pages;
    setState(() {
      _pages = lesson == null ? null : PageController(initialPage: lesson);
      _open = lesson;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => old?.dispose());
  }

  void _turnTo(int page) {
    _pages?.animateToPage(page, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
  }

  @override
  Widget build(BuildContext context) {
    final open = _open;
    return PopScope(
      canPop: open == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _read(null);
      },
      child: Scaffold(
        backgroundColor: AppColors.softBackground,
        body: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 4, 8, 0),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    // From a lesson, back to the list; from the list, closes the guide.
                    const KuboBackButton(),
                    TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(tr('Skip'))),
                  ],
                ),
              ),
              Expanded(child: open == null ? _list() : _reader(open)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _list() {
    var index = 0;
    return ListView(
      // Back from a lesson, the list is where it was left.
      key: const PageStorageKey('guide-lessons'),
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 28),
      children: [
        Text(
          tr('From first photo to last kilo.'),
          style: const TextStyle(
            color: AppColors.black,
            fontSize: 32,
            fontWeight: FontWeight.w800,
            height: 1.12,
            letterSpacing: -0.6,
          ),
        ),
        const SizedBox(height: 14),
        Text(
          tr('How to use Kubo, in {count} short lessons for sellers and buyers. Go in order, or jump to the one you need.', {
            'count': _entries.length,
          }),
          style: const TextStyle(color: AppColors.gray, fontSize: 16, height: 1.55),
        ),
        const SizedBox(height: 24),
        for (final group in guideGroups) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
            child: Text(
              tr(group.title),
              style: const TextStyle(color: AppColors.gray, fontSize: 14, fontWeight: FontWeight.w700),
            ),
          ),
          for (final (number, lesson) in group.lessons.indexed) _lessonLink(index++, number + 1, lesson),
          const SizedBox(height: 18),
        ],
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Text(
            tr('Language'),
            style: const TextStyle(color: AppColors.gray, fontSize: 14, fontWeight: FontWeight.w700),
          ),
        ),
        const SizedBox(height: 8),
        const LanguageChoices(),
        const SizedBox(height: 20),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Text(
            tr('The pictures show sample people, listings and prices. Maps © OpenStreetMap contributors.'),
            style: const TextStyle(color: AppColors.gray, fontSize: 12, height: 1.45),
          ),
        ),
      ],
    );
  }

  Widget _lessonLink(int index, int number, GuideLesson lesson) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => _read(index),
        borderRadius: BorderRadius.circular(16),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 50),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            child: Row(
              children: [
                _NumberBadge(number, background: AppColors.white),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    tr(lesson.title),
                    style: const TextStyle(color: AppColors.black, fontSize: 16, fontWeight: FontWeight.w600, height: 1.3),
                  ),
                ),
                const Icon(Icons.chevron_right, color: AppColors.gray),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _reader(int open) {
    final isFirst = open == 0;
    final isLast = open == _entries.length - 1;
    return Column(
      children: [
        Expanded(
          child: PageView.builder(
            key: ValueKey(_pages),
            controller: _pages,
            itemCount: _entries.length,
            onPageChanged: (page) => setState(() => _open = page),
            itemBuilder: (_, page) => _LessonView(entry: _entries[page]),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 10, 18, 14),
          child: Row(
            children: [
              if (!isFirst) ...[
                IconButton.outlined(
                  tooltip: tr('Previous lesson'),
                  onPressed: () => _turnTo(open - 1),
                  style: IconButton.styleFrom(
                    minimumSize: const Size(50, 50),
                    backgroundColor: AppColors.white,
                    side: const BorderSide(color: AppColors.border),
                  ),
                  icon: const Icon(Icons.arrow_back, color: AppColors.black),
                ),
                const SizedBox(width: 12),
              ],
              Expanded(
                child: FilledButton(
                  style: FilledButton.styleFrom(minimumSize: const Size(0, 50)),
                  onPressed: isLast ? () => Navigator.of(context).pop() : () => _turnTo(open + 1),
                  child: Text(isLast ? tr('Start Using Kubo') : tr('Next Lesson'), textAlign: TextAlign.center),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// One lesson on a white card: the steps and tip, with the phone below them
/// on a phone and beside them on a tablet.
class _LessonView extends StatelessWidget {
  const _LessonView({required this.entry});

  final _Entry entry;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 720;
        final phone = GuidePhone(asset: entry.lesson.screenAsset, label: tr(entry.lesson.screenLabel));
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 28),
          child: Center(
            child: Container(
              constraints: const BoxConstraints(maxWidth: 860),
              width: double.infinity,
              padding: wide ? const EdgeInsets.all(40) : const EdgeInsets.fromLTRB(24, 28, 24, 36),
              decoration: BoxDecoration(
                color: AppColors.white,
                borderRadius: BorderRadius.circular(28),
                boxShadow: const [
                  BoxShadow(color: Color(0x59221F1F), offset: Offset(0, 18), blurRadius: 40, spreadRadius: -26),
                ],
              ),
              child: wide
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [Expanded(child: _text()), const SizedBox(width: 44), phone],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [_text(), const SizedBox(height: 36), Center(child: phone)],
                    ),
            ),
          ),
        );
      },
    );
  }

  Widget _text() {
    final (:group, :number, :lesson) = entry;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          group.lessons.length == 1
              ? tr(group.title)
              : tr('{group}, lesson {number} of {count}', {
                  'group': tr(group.title),
                  'number': number,
                  'count': group.lessons.length,
                }),
          style: const TextStyle(color: AppColors.green, fontSize: 14, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 10),
        Text(
          tr(lesson.title),
          style: const TextStyle(
            color: AppColors.black,
            fontSize: 27,
            fontWeight: FontWeight.w800,
            height: 1.15,
            letterSpacing: -0.5,
          ),
        ),
        const SizedBox(height: 22),
        for (final (index, step) in lesson.steps.indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _NumberBadge(index + 1),
                const SizedBox(width: 14),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text.rich(
                      TextSpan(children: _boldParts(tr(step))),
                      style: const TextStyle(color: AppColors.black, fontSize: 16, height: 1.5),
                    ),
                  ),
                ),
              ],
            ),
          ),
        const SizedBox(height: 6),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          decoration: BoxDecoration(color: _tipBackground, borderRadius: BorderRadius.circular(18)),
          child: Text(tr(lesson.tip), style: const TextStyle(color: _tipText, fontSize: 15, height: 1.5)),
        ),
      ],
    );
  }

  // "Tap **Save**." with Save in bold: every second part is between marks.
  static List<TextSpan> _boldParts(String text) => [
        for (final (index, part) in text.split('**').indexed)
          TextSpan(text: part, style: index.isOdd ? const TextStyle(fontWeight: FontWeight.w700) : null),
      ];
}

/// A number in a circle, which grows with the phone's text size.
class _NumberBadge extends StatelessWidget {
  const _NumberBadge(this.number, {this.background = _greenSoft});

  final int number;
  final Color background;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.textScalerOf(context).scale(29);
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: background, shape: BoxShape.circle),
      child: Text(
        '$number',
        style: const TextStyle(color: AppColors.green, fontSize: 14, fontWeight: FontWeight.w700, height: 1),
      ),
    );
  }
}
