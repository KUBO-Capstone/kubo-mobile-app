import 'package:flutter/material.dart';

/// How long an Undo stays on screen.
const Duration kuboUndoDuration = Duration(seconds: 5);

/// Says what was just removed or cleared, with an Undo button that puts it
/// back, for [duration]. For actions someone might regret: taking a listing
/// out of Saved, removing a photo, clearing or deleting a draft.
///
/// Replaces any snackbar already showing, so a run of removals offers to
/// undo the latest one. A snackbar with an action stays up until dismissed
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
  messenger.hideCurrentSnackBar();
  return messenger.showSnackBar(
    SnackBar(
      content: Text(message),
      duration: duration,
      persist: false,
      action: SnackBarAction(label: 'Undo', onPressed: onUndo),
    ),
  );
}
