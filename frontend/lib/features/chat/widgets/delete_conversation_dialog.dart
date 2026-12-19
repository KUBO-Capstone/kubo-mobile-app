import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../l10n/l10n.dart';

/// Asks before a chat is deleted, saying what deleting does: it leaves only
/// this user's inbox, [counterpartyName] keeps the whole chat, and a new
/// message brings it back. True means delete.
Future<bool> confirmDeleteConversation(BuildContext context, {required String counterpartyName}) async {
  final name = counterpartyName.trim().isEmpty ? tr('The other person') : counterpartyName.trim();
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      backgroundColor: AppColors.white,
      surfaceTintColor: Colors.transparent,
      title: Text(tr('Delete this chat?')),
      content: Text(
        tr('The chat and its messages will be removed from your inbox. ' '{name} will still see them, and if either of you sends a new message, ' 'the chat comes back with just the new messages.', {'name': name}),
        style: const TextStyle(color: AppColors.gray, height: 1.45),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: Text(tr('Cancel')),
        ),
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(true),
          style: TextButton.styleFrom(foregroundColor: Colors.red.shade700),
          child: Text(tr('Delete')),
        ),
      ],
    ),
  );
  return confirmed == true;
}
