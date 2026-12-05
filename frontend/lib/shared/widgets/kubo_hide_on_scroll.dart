import 'package:flutter/material.dart';

/// Whether bars that hide on scroll are showing. Scrolling down a little
/// way hides them, scrolling up a little way brings them back, and they are
/// always shown at the top of a page.
class HideOnScrollController extends ValueNotifier<bool> {
  HideOnScrollController() : super(true);

  /// How far the page has to move one way before the bars follow, so a
  /// finger resting on the screen does not make them flicker.
  static const double _threshold = 24;

  /// Distance scrolled in the current direction: positive down, negative up.
  double _travel = 0;

  void show() {
    _travel = 0;
    value = true;
  }

  void hide() {
    _travel = 0;
    value = false;
  }

  /// Feeds a scroll from somewhere below the scope. Only vertical scrolling
  /// counts: a row of chips or cards swiped sideways leaves the bars alone.
  void handleScroll(ScrollNotification notification) {
    if (notification is! ScrollUpdateNotification) return;
    final metrics = notification.metrics;
    if (metrics.axis != Axis.vertical) return;
    if (metrics.pixels <= metrics.minScrollExtent) {
      // At the top (or pulled past it to refresh): always shown.
      if (!value) show();
      return;
    }
    // Bouncing back from the end of a list moves up without the user
    // asking for the bars.
    if (metrics.pixels >= metrics.maxScrollExtent) return;
    final delta = notification.scrollDelta ?? 0;
    if (delta == 0) return;
    if ((delta > 0) != (_travel > 0)) _travel = 0;
    _travel += delta;
    if (_travel > _threshold && value) {
      hide();
    } else if (_travel < -_threshold && !value) {
      show();
    }
  }
}

/// Watches the scrolling of everything below it and drives the
/// [HideOnScroll] bars below it. The app shell has one for every tab; a page
/// pushed above the shell that draws the bottom bar has its own.
class HideOnScrollScope extends StatefulWidget {
  const HideOnScrollScope({super.key, this.controller, required this.child});

  /// Lets the owner show the bars again (the shell does on a tab change).
  /// The scope makes its own when none is given.
  final HideOnScrollController? controller;
  final Widget child;

  /// The nearest scope's controller, or null when there is none (the bars
  /// then always show).
  static HideOnScrollController? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_HideOnScrollInherited>()?.controller;

  @override
  State<HideOnScrollScope> createState() => _HideOnScrollScopeState();
}

class _HideOnScrollScopeState extends State<HideOnScrollScope> {
  HideOnScrollController? _own;

  HideOnScrollController get _controller => widget.controller ?? (_own ??= HideOnScrollController());

  @override
  void dispose() {
    _own?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    return NotificationListener<Notification>(
      onNotification: (notification) {
        if (notification is ScrollNotification) {
          controller.handleScroll(notification);
        } else if (notification is ScrollMetricsNotification) {
          // A list that shrinks (a filter, a search) can land back at the
          // top without any scrolling: the bars come back then too.
          final metrics = notification.metrics;
          if (metrics.axis == Axis.vertical && metrics.pixels <= metrics.minScrollExtent && !controller.value) {
            controller.show();
          }
        }
        return false;
      },
      child: _HideOnScrollInherited(controller: controller, child: widget.child),
    );
  }
}

class _HideOnScrollInherited extends InheritedWidget {
  const _HideOnScrollInherited({required this.controller, required super.child});

  final HideOnScrollController controller;

  @override
  bool updateShouldNotify(_HideOnScrollInherited oldWidget) => oldWidget.controller != controller;
}

/// Which screen edge a [HideOnScroll] bar slides away toward.
enum HideOnScrollEdge { top, bottom }

/// A bar that slides away (and gives its space to the page) while the
/// nearest [HideOnScrollScope] says the bars are hidden.
class HideOnScroll extends StatefulWidget {
  const HideOnScroll({super.key, required this.edge, required this.child});

  final HideOnScrollEdge edge;
  final Widget child;

  @override
  State<HideOnScroll> createState() => _HideOnScrollState();
}

class _HideOnScrollState extends State<HideOnScroll> with SingleTickerProviderStateMixin {
  late final AnimationController _animation = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 260),
    value: 1,
  );
  late final CurvedAnimation _curve = CurvedAnimation(parent: _animation, curve: Curves.easeInOutCubic);
  HideOnScrollController? _controller;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final controller = HideOnScrollScope.maybeOf(context);
    if (controller == _controller) return;
    _controller?.removeListener(_follow);
    _controller = controller;
    controller?.addListener(_follow);
    _animation.value = (controller?.value ?? true) ? 1 : 0;
  }

  void _follow() {
    if (_controller?.value ?? true) {
      _animation.forward();
    } else {
      _animation.reverse();
    }
  }

  @override
  void dispose() {
    _controller?.removeListener(_follow);
    _curve.dispose();
    _animation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizeTransition(
      sizeFactor: _curve,
      // A top bar keeps its bottom edge against the page and slides up out
      // of sight; a bottom bar keeps its top edge and slides down.
      alignment: widget.edge == HideOnScrollEdge.top ? Alignment.bottomCenter : Alignment.topCenter,
      child: FadeTransition(opacity: _curve, child: widget.child),
    );
  }
}
