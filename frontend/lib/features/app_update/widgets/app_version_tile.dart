import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../l10n/l10n.dart';
import '../../../shared/data/app_updates.dart';
import 'app_update_dialog.dart';

/// Account Settings' line for the app's version: up to date, or an update
/// to tap. Tapping it otherwise checks again.
class AppVersionTile extends StatefulWidget {
  const AppVersionTile({super.key});

  @override
  State<AppVersionTile> createState() => _AppVersionTileState();
}

class _AppVersionTileState extends State<AppVersionTile> {
  AppUpdates get _updates => AppUpdates.instance;

  @override
  void initState() {
    super.initState();
    // After this frame: a check changes the state others are drawn from,
    // which must not happen while they are being built.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _updates.checkIfStale();
    });
  }

  String _subtitle(AppUpdateState state) {
    final version = state.installed?.version;
    if (version == null) return tr('Checking for updates…');
    return switch (state.status) {
      AppUpdateStatus.checking => tr('Version {version} · Checking for updates…', {'version': version}),
      AppUpdateStatus.upToDate => tr('Version {version} · Up to date', {'version': version}),
      AppUpdateStatus.available => tr('Version {version} · Update available: {latest}', {'version': version, 'latest': state.release!.version}),
      AppUpdateStatus.failed => tr('Version {version} · Could not check for updates. Tap to try again.', {'version': version}),
      AppUpdateStatus.unsupported => tr('Version {version}', {'version': version}),
    };
  }

  VoidCallback? _onTap(AppUpdateState state) => switch (state.status) {
        // A required update is already on screen (RequiredUpdateGate).
        AppUpdateStatus.available => state.required ? null : () => AppUpdatePrompt.show(context, state.release!, updates: _updates),
        AppUpdateStatus.upToDate || AppUpdateStatus.failed => _updates.check,
        AppUpdateStatus.checking || AppUpdateStatus.unsupported => null,
      };

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<AppUpdateState>(
      valueListenable: _updates.state,
      builder: (context, state, _) {
        final available = state.status == AppUpdateStatus.available;
        return ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
          leading: Icon(available ? Icons.system_update : Icons.info_outline, color: available ? AppColors.green : AppColors.black),
          title: Text(tr('App Version'), style: const TextStyle(color: AppColors.black, fontWeight: FontWeight.w700)),
          subtitle: Text(_subtitle(state), style: available ? const TextStyle(color: AppColors.green, fontWeight: FontWeight.w600) : null),
          trailing: available
              ? FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: AppColors.green, visualDensity: VisualDensity.compact),
                  onPressed: _onTap(state),
                  child: Text(tr('Update')),
                )
              : null,
          onTap: _onTap(state),
        );
      },
    );
  }
}
