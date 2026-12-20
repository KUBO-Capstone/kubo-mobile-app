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
/// last check is old) and shows the popup when one is due.
abstract final class AppUpdatePrompt {
  static bool _showing = false;

  static Future<void> check(GlobalKey<NavigatorState> navigatorKey, {bool onlyIfStale = false}) async {
    final updates = AppUpdates.instance;
    await (onlyIfStale ? updates.checkIfStale() : updates.check());
    if (_showing || !await updates.shouldPrompt()) return;
    final context = navigatorKey.currentContext;
    final state = updates.state.value;
    final release = state.release;
    if (context == null || !context.mounted || release == null) return;
    _showing = true;
    try {
      await showAppUpdateDialog(context, release: release, required: state.required, updates: updates);
      // Closed some other way than Later (Back, Close after the installer):
      // the same, so returning to the app does not show it again at once.
      // An installed update restarts the app, so this only counts when it
      // was not installed.
      if (!state.required) await updates.putOff(release);
    } finally {
      _showing = false;
    }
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

  /// The APK is saved: Install opens the installer again without downloading.
  bool _downloaded = false;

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
      if (!_downloaded) {
        await widget.updates.download(
          widget.release,
          onProgress: (received) {
            if (mounted) setState(() => _progress = received);
          },
          cancel: cancel,
        );
        _downloaded = true;
      }
      await widget.updates.install(widget.release);
      if (mounted) setState(() => _step = _Step.installing);
    } on AppUpdateException catch (error) {
      // A file the installer refused is fetched again on the next try.
      _downloaded = false;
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
