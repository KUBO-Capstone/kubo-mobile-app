import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../l10n/l10n.dart';
import '../../../shared/data/message_service.dart';
import 'counter_offer_dialog.dart' show formatAmount;

/// Asks [userId] to confirm taking back the offer or counter-offer they have
/// on the table in [conversation]. Withdrawals are limited per listing, so it
/// says how many are left and what happens to the negotiation: it closes,
/// or the offer before it goes back on the table. True when confirmed.
///
/// Used by the chat's offer card and the listing page's Withdraw Offer.
Future<bool> confirmWithdrawOffer(
  BuildContext context,
  ConversationRecord conversation,
  int userId,
) async {
  final left = conversation.withdrawalsLeft;
  final previous = conversation.offerBeforeCurrent;
  final isCounter = conversation.isSeller(userId) || previous != null;
  final what = isCounter ? tr('counter-offer') : tr('offer');
  final outcome =
      previous == null
          ? tr('This closes the negotiation. You can make a new offer afterwards.')
          : tr('The previous offer of PHP {price} × ' '{quantity} {unit} goes back on the table, ' 'and the history stays in the chat.', {'price': formatAmount(previous.price), 'quantity': formatAmount(previous.quantity), 'unit': conversation.unit});
  final allowance =
      left == null
          ? null
          : left <= 1
          ? tr('This is your last withdrawal on this listing.')
          : tr('You can withdraw {left} more {times} on this listing after this.', {'left': left - 1, 'times': left - 1 == 1 ? tr('time') : tr('times')});
  final confirmed = await showDialog<bool>(
    context: context,
    builder:
        (dialogContext) => AlertDialog(
          title: Text(tr('Withdraw your {what}?', {'what': what})),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(outcome),
              if (allowance != null) ...[
                const SizedBox(height: 12),
                Text(
                  allowance,
                  style: TextStyle(
                    color: left! <= 1 ? Colors.redAccent : AppColors.gray,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(dialogContext).pop(false), child: Text(tr('Keep It'))),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              style: TextButton.styleFrom(foregroundColor: Colors.redAccent),
              child: Text(tr('Withdraw {what}', {'what': isCounter ? tr('Counter') : tr('Offer')})),
            ),
          ],
        ),
  );
  return confirmed == true;
}
