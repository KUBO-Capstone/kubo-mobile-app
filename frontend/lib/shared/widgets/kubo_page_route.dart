import 'package:flutter/material.dart';

/// A page route whose page can say what it hands back however it is left:
/// its own back button, the Android back button or gesture, or the iOS
/// swipe from the left edge.
///
/// A page that pops with a result (the listing page's "changed", the order
/// page's "changed") used to need `PopScope(canPop: false)` to put the
/// result in, which also turns the iOS swipe-back off. With this route the
/// page registers a getter instead ([KuboPageRoute.resultOnPop]) and lets
/// every kind of back through; the getter's value is the result whenever
/// the page is popped without one.
class KuboPageRoute<T> extends MaterialPageRoute<T> {
  KuboPageRoute({required super.builder, super.settings, super.fullscreenDialog});

  T? Function()? _resultOnPop;

  @override
  T? get currentResult => _resultOnPop?.call() ?? super.currentResult;

  /// Called by the page (e.g. from didChangeDependencies) to supply its
  /// result. Does nothing when the page was opened with another route
  /// (a test, or a caller that does not need the result).
  static void resultOnPop<T>(BuildContext context, T? Function() result) {
    final route = ModalRoute.of(context);
    if (route is KuboPageRoute<T>) route._resultOnPop = result;
  }
}

/// Wraps a page that hands back [result] however it is left. In place of
/// `PopScope(canPop: false)`, which put the result in but also turned off
/// the iOS swipe from the left edge.
class KuboResultOnPop<T> extends StatelessWidget {
  const KuboResultOnPop({super.key, required this.result, required this.child});

  final T? Function() result;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    KuboPageRoute.resultOnPop<T>(context, result);
    return child;
  }
}
