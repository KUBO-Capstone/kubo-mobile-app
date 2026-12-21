import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../l10n/l10n.dart';
import '../../../shared/data/app_updates.dart';

/// The popup offering [release]: Update downloads it in the app, with
/// progress, and opens Android's installer. A [required] update cannot be
/// closed or put off.
Future<void> showAppUpdateDialog(
  BuildContext context, {
  required AppRelease release,
  required bool required,
  AppUpdates? updates,
}) {
  return showDialog<void>(
    context: context,
    barrierDismissible: !required,
    builder: (_) => AppUpdateDialog(release: release, required: required, updates: updates ?? AppUpdates.instance),
  );
}

/// Checks for an update (on launch, and on returning to the app once the
/// last check is old) and shows the popup when one is due. A required
/// update is shown by [RequiredUpdateGate] instead.
abstract final class AppUpdatePrompt {
  static bool _showing = false;

  static Future<void> check(GlobalKey<NavigatorState> navigatorKey, {bool onlyIfStale = false}) async {
    final updates = AppUpdates.instance;
    await (onlyIfStale ? updates.checkIfStale() : updates.check());
    if (!await updates.shouldPrompt()) return;
    final state = updates.state.value;
    final release = state.release;
    final context = navigatorKey.currentContext;
    if (state.required || release == null || context == null || !context.mounted) return;
    await show(context, release, updates: updates, putOffWhenClosed: true);
  }

  /// The popup for an update that can wait, unless one is up already: the
  /// one way in for both the automatic popup and Account Settings. Closed
  /// any way but by installing, [putOffWhenClosed] counts it as Later, so
  /// returning to the app does not show it again at once. (An installed
  /// update restarts the app.)
  static Future<void> show(
    BuildContext context,
    AppRelease release, {
    AppUpdates? updates,
    bool putOffWhenClosed = false,
  }) async {
    // Checked and taken in one step: two checks finishing together open one popup.
    if (_showing) return;
    _showing = true;
    final source = updates ?? AppUpdates.instance;
    try {
      await showAppUpdateDialog(context, release: release, required: false, updates: source);
      if (putOffWhenClosed) await source.putOff(release);
    } finally {
      _showing = false;
    }
  }
}

/// Goes above every screen (MaterialApp.builder). While this app is older
/// than the server's minimum build, it covers the app with the update
/// popup. Being above the Navigator, nothing gets past it: a tapped
/// notification or share link opens its screen underneath, and logging out
/// replaces the screens underneath, while the popup stays. Nothing under it
/// keeps the keyboard, and Back does nothing ([blocksBack], which KuboApp
/// asks before the Navigator hears of it).
class RequiredUpdateGate extends StatelessWidget {
  const RequiredUpdateGate({super.key, required this.child});

  final Widget child;

  /// Whether the gate is up, so system Back must not reach the screens under it.
  static bool get blocksBack => AppUpdates.instance.state.value.required;

  @override
  Widget build(BuildContext context) {
    final updates = AppUpdates.instance;
    return ValueListenableBuilder<AppUpdateState>(
      valueListenable: updates.state,
      child: child,
      builder: (context, state, child) {
        final release = state.required ? state.release : null;
        // The app stays first in the stack either way, so it keeps its state.
        return Stack(
          fit: StackFit.expand,
          children: [
            ExcludeFocus(excluding: release != null, child: child!),
            if (release != null) ...[
              const ModalBarrier(dismissible: false, color: Colors.black54),
              Center(child: AppUpdateDialog(release: release, required: true, updates: updates)),
            ],
          ],
        );
      },
    );
  }
}

enum _Step { offer, downloading, installing }

class AppUpdateDialog extends StatefulWidget {
  const AppUpdateDialog({super.key, required this.release, required this.required, required this.updates});

  final AppRelease release;
  final bool required;
  final AppUpdates updates;

  @override
  State<AppUpdateDialog> createState() => _AppUpdateDialogState();
}

class _AppUpdateDialogState extends State<AppUpdateDialog> {
  _Step _step = _Step.offer;
  double? _progress;
  String? _error;
  DownloadCancel? _cancel;

  /// The release whose APK is saved: Install opens the installer on it again
  /// without downloading. Null until then, and after a failure.
  AppRelease? _downloaded;

  @override
  void dispose() {
    _cancel?.cancel();
    super.dispose();
  }

  Future<void> _update() async {
    setState(() {
      _step = _Step.downloading;
      _progress = null;
      _error = null;
    });
    final cancel = _cancel = DownloadCancel();
    try {
      // Each download asks for a fresh link: the one from the check expires.
      final downloaded = _downloaded ??= await widget.updates.download(
        widget.release,
        onProgress: (received) {
          if (mounted) setState(() => _progress = received);
        },
        cancel: cancel,
      );
      await widget.updates.install(downloaded);
      if (mounted) setState(() => _step = _Step.installing);
    } on AppUpdateException catch (error) {
      // A file the installer refused is fetched again on the next try.
      _downloaded = null;
      if (!mounted) return;
      setState(() {
        _step = _Step.offer;
        _error = cancel.isCancelled ? null : error.message;
      });
    }
  }

  Future<void> _later() async {
    await widget.updates.putOff(widget.release);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final release = widget.release;
    final progress = _progress;
    final green = FilledButton.styleFrom(backgroundColor: AppColors.green);
    return PopScope(
      // A required update stays up; a download in progress is cancelled with its button.
      canPop: !widget.required && _step != _Step.downloading,
      child: AlertDialog(
        title: Text(widget.required ? tr('Update required') : tr('Update available')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.required
                  ? tr('This version of Kubo is no longer supported. Update to {version} to keep using the app.', {'version': release.version})
                  : tr('Kubo {version} is ready to install.', {'version': release.version}),
            ),
            if (release.notes.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(release.notes, style: const TextStyle(color: AppColors.gray, fontSize: 13)),
            ],
            if (_step == _Step.downloading) ...[
              const SizedBox(height: 16),
              LinearProgressIndicator(value: progress, color: AppColors.green),
              const SizedBox(height: 6),
              Text(
                progress == null
                    ? tr('Downloading…')
                    : tr('Downloading… {percent}%', {'percent': (progress * 100).floor()}),
                style: const TextStyle(color: AppColors.gray, fontSize: 13),
              ),
            ],
            if (_step == _Step.installing) ...[
              const SizedBox(height: 12),
              Text(tr('Finish the update in the installer. If you closed it, tap Install.')),
            ],
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(_error!, style: TextStyle(color: Colors.red.shade700, fontSize: 13)),
            ],
          ],
        ),
        actions: switch (_step) {
          _Step.offer => [
              if (!widget.required) TextButton(onPressed: _later, child: Text(tr('Later'))),
              FilledButton(
                style: green,
                onPressed: _update,
                child: Text(_error != null ? tr('Try Again') : tr('Update')),
              ),
            ],
          _Step.downloading => [
              TextButton(onPressed: () => _cancel?.cancel(), child: Text(tr('Cancel'))),
            ],
          _Step.installing => [
              if (!widget.required) TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(tr('Close'))),
              FilledButton(style: green, onPressed: _update, child: Text(tr('Install'))),
            ],
        },
      ),
    );
  }
}
