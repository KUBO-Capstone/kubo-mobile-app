import 'package:flutter/material.dart';

import '../../core/constants/app_colors.dart';
import '../../l10n/l10n.dart';

/// The languages, each under its own name, as a sheet. Opened from Account
/// Settings and the Explore menu; the app changes as soon as one is tapped.
Future<void> showLanguageSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: AppColors.white,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (sheetContext) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              tr('Language'),
              style: const TextStyle(color: AppColors.black, fontSize: 17, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 4),
            Text(
              tr('Listings and messages stay in the language they were written in.'),
              style: const TextStyle(color: AppColors.gray, fontSize: 12),
            ),
            const SizedBox(height: 12),
            LanguageChoices(onChosen: () => Navigator.of(sheetContext).pop()),
          ],
        ),
      ),
    ),
  );
}

/// One row per language, the one in use ticked.
class LanguageChoices extends StatelessWidget {
  const LanguageChoices({super.key, this.onChosen});

  final VoidCallback? onChosen;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<AppLanguage>(
      valueListenable: AppLanguageController.instance,
      builder: (context, current, _) => Column(
        children: [
          for (final language in AppLanguage.values)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Material(
                color: AppColors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                  side: BorderSide(
                    color: language == current ? AppColors.green : AppColors.border,
                    width: language == current ? 1.5 : 1,
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: ListTile(
                  selected: language == current,
                  selectedColor: AppColors.black,
                  title: Text(language.label, style: const TextStyle(fontWeight: FontWeight.w600)),
                  trailing: language == current ? const Icon(Icons.check_circle, color: AppColors.green) : null,
                  onTap: () {
                    AppLanguageController.instance.choose(language);
                    onChosen?.call();
                  },
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Every language side by side, the one in use filled in: for the login
/// page, where a first-time user has to find their language at a glance.
class LanguageToggle extends StatelessWidget {
  const LanguageToggle({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<AppLanguage>(
      valueListenable: AppLanguageController.instance,
      builder: (context, current, _) => Material(
        color: AppColors.white,
        shape: const StadiumBorder(side: BorderSide(color: AppColors.border)),
        clipBehavior: Clip.antiAlias,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final language in AppLanguage.values)
              Semantics(
                button: true,
                selected: language == current,
                child: InkWell(
                  onTap: () => AppLanguageController.instance.choose(language),
                  child: Ink(
                    color: language == current ? AppColors.green : AppColors.white,
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 44),
                      alignment: Alignment.center,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Text(
                        language.label,
                        style: TextStyle(
                          color: language == current ? AppColors.white : AppColors.black,
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
