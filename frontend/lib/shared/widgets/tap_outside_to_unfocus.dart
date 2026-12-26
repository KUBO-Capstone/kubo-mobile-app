import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

/// Tapping anywhere outside the text field being typed into takes the focus
/// off it, which closes the keyboard. Flutter leaves the keyboard up on
/// phones, so without this only the phone's Back button closes it.
///
/// One for the app, placed by KuboApp above every screen, dialog and sheet.
/// The tap still does what it would have done: a button tapped while typing
/// is pressed as usual. Dragging does not count, so a form can be scrolled
/// while typing, and tapping another field moves straight to that one.
///
/// Buttons that belong with a field (Send beside the chat message, Clear in
/// a search bar) keep the keyboard up by sharing a [TextFieldTapRegion] with
/// it. A field's own prefix and suffix icons already count as the field.
class TapOutsideToUnfocus extends StatefulWidget {
  const TapOutsideToUnfocus({super.key, required this.child});

  final Widget child;

  @override
  State<TapOutsideToUnfocus> createState() => _TapOutsideToUnfocusState();
}

class _TapOutsideToUnfocusState extends State<TapOutsideToUnfocus> {
  /// Where the last touch outside the field began.
  PointerDownEvent? _down;

  // These replace what text fields do by default for the two intents.
  late final Map<Type, Action<Intent>> _actions = {
    EditableTextTapOutsideIntent: CallbackAction<EditableTextTapOutsideIntent>(
      onInvoke: (intent) => _down = intent.pointerDownEvent,
    ),
    EditableTextTapUpOutsideIntent: CallbackAction<EditableTextTapUpOutsideIntent>(onInvoke: _onUp),
  };

  Object? _onUp(EditableTextTapUpOutsideIntent intent) {
    final down = _down;
    final up = intent.pointerUpEvent;
    if (down == null || down.pointer != up.pointer) return null;
    _down = null;
    if ((up.position - down.position).distance <= kTouchSlop) intent.focusNode.unfocus();
    return null;
  }

  @override
  Widget build(BuildContext context) => Actions(actions: _actions, child: widget.child);
}
