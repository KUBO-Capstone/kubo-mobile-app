import 'dart:async';

import 'package:flutter/widgets.dart';

/// Keeps the text field being typed into in the middle of its form.
///
/// Flutter only scrolls a focused field until its bottom edge clears the
/// keyboard, which on a long form leaves it pressed against the keyboard (or
/// hidden under a pinned bottom button), and on a small phone a field near
/// the top can end up under the app bar. Whenever a text field gains focus,
/// and again once the keyboard has finished opening (the screen's size
/// changes), this scrolls the nearest vertical scroll view so the field sits
/// in the middle of the space left. Fields outside a scroll view (the chat
/// composer, search bars) are left alone.
///
/// One for the app, installed by KuboApp; it reacts to focus wherever it is.
class FocusedFieldScroller with WidgetsBindingObserver {
  FocusedFieldScroller({this.settleDelay = const Duration(milliseconds: 120)});

  /// Waits for the keyboard's own animation and Flutter's first scroll to
  /// finish, so the two do not fight.
  final Duration settleDelay;

  Timer? _pending;
  bool _attached = false;

  void attach() {
    if (_attached) return;
    _attached = true;
    FocusManager.instance.addListener(_schedule);
    WidgetsBinding.instance.addObserver(this);
  }

  void detach() {
    if (!_attached) return;
    _attached = false;
    _pending?.cancel();
    FocusManager.instance.removeListener(_schedule);
    WidgetsBinding.instance.removeObserver(this);
  }

  // The keyboard opening or closing changes the view's insets.
  @override
  void didChangeMetrics() => _schedule();

  void _schedule() {
    _pending?.cancel();
    _pending = Timer(settleDelay, _scrollFocusedFieldIntoView);
  }

  void _scrollFocusedFieldIntoView() {
    final context = FocusManager.instance.primaryFocus?.context;
    if (context == null || !context.mounted) return;
    // Only text fields: a focused button or chip should not move the page.
    if (context.findAncestorWidgetOfExactType<EditableText>() == null) return;
    ensureFieldVisible(context);
  }
}

/// [ensureFieldVisible] for the field under [key], once the frame being
/// built is laid out: a form calls this as it marks its problems, and the
/// error text it is about to show changes where everything sits. The form
/// must build every field (a Column, not a lazy ListView), or one far down
/// has no context to scroll to.
void ensureFieldVisibleAfterLayout(GlobalKey key) {
  WidgetsBinding.instance.addPostFrameCallback((_) {
    final context = key.currentContext;
    if (context != null && context.mounted) ensureFieldVisible(context);
  });
}

/// Scrolls the nearest vertical scroll view around [context] so it is in the
/// middle of the visible area. Horizontal scrollers (photo strips, chips) are
/// skipped, so nothing jumps sideways.
void ensureFieldVisible(BuildContext context, {Duration duration = const Duration(milliseconds: 250)}) {
  var scrollable = Scrollable.maybeOf(context);
  while (scrollable != null && axisDirectionToAxis(scrollable.axisDirection) != Axis.vertical) {
    scrollable = Scrollable.maybeOf(scrollable.context);
  }
  final target = context.findRenderObject();
  if (scrollable == null || target == null || !target.attached) return;
  final position = scrollable.position;
  if (!position.hasContentDimensions || !position.hasViewportDimension) return;
  position.ensureVisible(
    target,
    alignment: 0.5,
    duration: duration,
    curve: Curves.easeOut,
    alignmentPolicy: ScrollPositionAlignmentPolicy.explicit,
  );
}
