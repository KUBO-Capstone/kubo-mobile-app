import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../l10n/l10n.dart';
import '../providers/profile_page_controller.dart';

/// Tab row used to switch between the profile sections.
class ProfileSectionTabBar extends StatelessWidget {
  const ProfileSectionTabBar({
    super.key,
    required this.selectedSection,
    required this.onSectionSelected,
    this.showSavedTab = true,
    this.showOrdersTab = true,
  });

  /// Currently selected section.
  final ProfileSection selectedSection;

  /// Callback invoked when a section tab is tapped.
  final ValueChanged<ProfileSection> onSectionSelected;

  /// Whether the Saved tab should be shown.
  final bool showSavedTab;

  /// Whether the Orders tab should be shown (own profile only).
  final bool showOrdersTab;

  /// The tabs are sized by their labels whenever that leaves at least this
  /// much between two labels, so every label stays on one line (in Filipino
  /// on a 360-wide phone the gaps are about 6). With text too large for
  /// that, they share the row equally and long labels wrap.
  static const double _minGap = 2;

  @override
  Widget build(BuildContext context) {
    final tabs = <(String, ProfileSection)>[
      (tr('Listings'), ProfileSection.listings),
      (tr('Reviews'), ProfileSection.reviews),
      (tr('About'), ProfileSection.about),
      if (showSavedTab) (tr('Saved'), ProfileSection.saved),
      if (showOrdersTab) (tr('Orders'), ProfileSection.orders),
    ];
    return Container(
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: AppColors.border, width: 1)),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          // Each tab is its label plus an equal share of the space left over,
          // so the gaps between labels are even whatever their lengths (in
          // Filipino, "Mga Listing" is twice as long as "Tungkol"). Equal
          // widths would crowd the long labels and space out the short ones.
          final widths = _labelWidths(context, [for (final (label, _) in tabs) label]);
          final gap = (constraints.maxWidth - widths.fold(0.0, (sum, width) => sum + width)) / tabs.length;
          final byLabel = gap >= _minGap;
          return Row(
            children: [
              for (final (index, (label, section)) in tabs.indexed)
                Expanded(
                  // Flex in hundredths of a pixel: the Row shares out the width
                  // exactly, with no rounding left to overflow.
                  flex: byLabel ? ((widths[index] + gap) * 100).round() : 1,
                  child: _ProfileTabButton(
                    label: label,
                    selected: selectedSection == section,
                    onTap: () => onSectionSelected(section),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  /// How wide each label is drawn, at the phone's text size.
  static List<double> _labelWidths(BuildContext context, List<String> labels) {
    final style = DefaultTextStyle.of(context).style.merge(_ProfileTabButton.labelStyle);
    final scaler = MediaQuery.textScalerOf(context);
    final direction = Directionality.of(context);
    return [
      for (final label in labels)
        () {
          final painter = TextPainter(
            text: TextSpan(text: label, style: style),
            textDirection: direction,
            textScaler: scaler,
            maxLines: 1,
          )..layout();
          final width = painter.width;
          painter.dispose();
          return width;
        }(),
    ];
  }
}

class _ProfileTabButton extends StatelessWidget {
  const _ProfileTabButton({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  /// The label's style apart from its colour; the tab bar measures labels
  /// with it. Selected or not, a label is the same width.
  static const labelStyle = TextStyle(fontSize: 14, fontWeight: FontWeight.w600);

  @override
  Widget build(BuildContext context) {
    final color = selected ? AppColors.green : AppColors.gray;

    return InkWell(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 16),
          Text(
            label,
            textAlign: TextAlign.center,
            style: labelStyle.copyWith(color: color),
          ),
          const SizedBox(height: 12),
          AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            height: 2,
            width: double.infinity,
            decoration: BoxDecoration(
              color: selected ? AppColors.green : Colors.transparent,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        ],
      ),
    );
  }
}
