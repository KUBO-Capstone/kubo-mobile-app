import 'dart:async';

import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';

/// How long an Undo stays on screen.
const Duration kuboUndoDuration = Duration(seconds: 5);

/// Says what was just removed or cleared, with an Undo button that puts it
/// back, for [duration]. For actions someone might regret: taking a listing
/// out of Saved, removing a photo, clearing or deleting a draft.
///
/// Replaces any snackbar already showing at once, so a run of removals
/// offers to undo the latest one. A snackbar with an action stays up until dismissed
/// unless told otherwise; this one goes after [duration].
ScaffoldFeatureController<SnackBar, SnackBarClosedReason> showUndoSnackBar(
  BuildContext context, {
  required String message,
  required VoidCallback onUndo,
  Duration duration = kuboUndoDuration,
}) {
  return showUndoSnackBarOn(ScaffoldMessenger.of(context), message: message, onUndo: onUndo, duration: duration);
}

/// [showUndoSnackBar] for a messenger looked up before an `await`.
ScaffoldFeatureController<SnackBar, SnackBarClosedReason> showUndoSnackBarOn(
  ScaffoldMessengerState messenger, {
  required String message,
  required VoidCallback onUndo,
  Duration duration = kuboUndoDuration,
}) {
  // Removed at once, not slid away, so the latest Undo shows straight away.
  // The old one's `closed` still completes (SnackBarClosedReason.remove).
  messenger.removeCurrentSnackBar();
  return messenger.showSnackBar(
    SnackBar(
      content: Text(message),
      duration: duration,
      persist: false,
      // Run once the action has hidden this snackbar, so a message [onUndo]
      // shows (say, that the photo could not go back) is not hidden with it.
      action: SnackBarAction(label: tr('Undo'), onPressed: () => scheduleMicrotask(onUndo)),
    ),
  );
}
