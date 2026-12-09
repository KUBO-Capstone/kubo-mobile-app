import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';

/// Asks before a chat is deleted, saying what deleting does: it leaves only
/// this user's inbox, [counterpartyName] keeps the whole chat, and a new
/// message brings it back. True means delete.
Future<bool> confirmDeleteConversation(BuildContext context, {required String counterpartyName}) async {
  final name = counterpartyName.trim().isEmpty ? 'The other person' : counterpartyName.trim();
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      backgroundColor: AppColors.white,
      surfaceTintColor: Colors.transparent,
      title: const Text('Delete this chat?'),
      content: Text(
        'The chat and its messages will be removed from your inbox. '
        '$name will still see them, and if either of you sends a new message, '
        'the chat comes back with just the new messages.',
        style: const TextStyle(color: AppColors.gray, height: 1.45),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(true),
          style: TextButton.styleFrom(foregroundColor: Colors.red.shade700),
          child: const Text('Delete'),
        ),
      ],
    ),
  );
  return confirmed == true;
}
