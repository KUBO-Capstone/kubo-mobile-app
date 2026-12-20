import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';

import '../../core/constants/api_config.dart';
import '../../l10n/l10n.dart';
import 'api_request.dart';
import 'app_preferences.dart';

/// The latest app the server knows of (GET /api/app/version; set on the
/// server when an APK is uploaded, docs/app_updates.md).
class AppRelease {
  const AppRelease({
    required this.version,
    required this.build,
    required this.minimumBuild,
    required this.notes,
    required this.downloadUrl,
  });

  factory AppRelease.fromJson(Map<String, dynamic> json) => AppRelease(
        version: json['version'] as String,
        build: (json['build'] as num).toInt(),
        minimumBuild: (json['minimumBuild'] as num?)?.toInt() ?? 0,
        notes: json['notes'] as String? ?? '',
        downloadUrl: json['downloadUrl'] as String,
      );

  /// What people see, e.g. 1.0.1.
  final String version;

  /// What is compared: pubspec's number after the +, Android's versionCode.
  final int build;

  /// Builds below this have to update before going on.
  final int minimumBuild;

  final String notes;

  /// A signed link, good for an hour after the check.
  final String downloadUrl;
}

/// This app's version: pubspec's `1.0.1+2` is version 1.0.1, build 2.
typedef InstalledVersion = ({String version, int build});

enum AppUpdateStatus {
  /// Nothing known yet, or asking the server.
  checking,
  upToDate,
  available,

  /// The server could not be asked; [AppUpdateState.error] says why.
  failed,

  /// iPhone: updates come from the App Store or TestFlight, so only the
  /// version is shown.
  unsupported,
}

@immutable
class AppUpdateState {
  const AppUpdateState(this.status, {this.installed, this.release, this.error});

  final AppUpdateStatus status;
  final InstalledVersion? installed;

  /// The newer app, while [status] is [AppUpdateStatus.available].
  final AppRelease? release;
  final String? error;

  /// This app is too old to go on: the update cannot be put off.
  bool get required {
    final release = this.release;
    final installed = this.installed;
    return release != null && installed != null && installed.build < release.minimumBuild;
  }
}

/// What the update could not do, in words for the person updating.
class AppUpdateException implements Exception {
  const AppUpdateException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// The Android side (MainActivity's kubo/app_update channel): where the
/// download goes, and opening the installer on it.
class AppInstaller {
  const AppInstaller();

  static const _channel = MethodChannel('kubo/app_update');

  Future<String> downloadPath() async => (await _channel.invokeMethod<String>('downloadPath'))!;

  /// Opens Android's installer. Throws [PlatformException] with code
  /// not_an_apk, other_app or older_build when the file is not this app at
  /// [build] or newer.
  Future<void> install(int build) => _channel.invokeMethod<void>('install', {'build': build});
}

/// Stops a download that is under way.
class DownloadCancel {
  bool _cancelled = false;
  void Function()? _stop;

  bool get isCancelled => _cancelled;

  void cancel() {
    _cancelled = true;
    _stop?.call();
  }
}

/// The app's updates: whether a newer APK is out, and getting it installed.
///
/// Android only. The app downloads the APK itself, with progress, then hands
/// it to Android's installer, which asks the person to confirm (and, the
/// first time, to allow installs from Kubo). An update keeps the app's data,
/// as long as the APK is signed with the same key as the installed app.
class AppUpdates {
  AppUpdates({
    http.Client? client,
    http.Client Function()? downloadClient,
    Future<InstalledVersion> Function()? installedVersion,
    AppInstaller installer = const AppInstaller(),
    bool? supported,
    DateTime Function()? now,
  })  : _client = client ?? apiClient(),
        _downloadClient = downloadClient ?? http.Client.new,
        _installedVersion = installedVersion ?? _readInstalledVersion,
        _installer = installer,
        _supported = supported ?? (!kIsWeb && defaultTargetPlatform == TargetPlatform.android),
        _now = now ?? DateTime.now;

  /// Tests replace it.
  static AppUpdates instance = AppUpdates();

  /// How long Later keeps the popup away for one version.
  static const laterFor = Duration(days: 1);

  /// How old a check can be before returning to the app checks again.
  static const staleAfter = Duration(hours: 6);

  final http.Client _client;
  final http.Client Function() _downloadClient;
  final Future<InstalledVersion> Function() _installedVersion;
  final AppInstaller _installer;
  final bool _supported;
  final DateTime Function() _now;

  final ValueNotifier<AppUpdateState> state = ValueNotifier(const AppUpdateState(AppUpdateStatus.checking));

  Future<void>? _checking;
  DateTime? _checkedAt;

  static Future<InstalledVersion> _readInstalledVersion() async {
    final info = await PackageInfo.fromPlatform();
    return (version: info.version, build: int.tryParse(info.buildNumber) ?? 0);
  }

  /// Asks the server for the latest app. Checks already under way are
  /// joined, not repeated.
  Future<void> check() => _checking ??= _check().whenComplete(() => _checking = null);

  /// [check], unless the last one is recent.
  Future<void> checkIfStale() async {
    final checkedAt = _checkedAt;
    if (checkedAt != null && _now().difference(checkedAt) < staleAfter) return;
    await check();
  }

  Future<void> _check() async {
    InstalledVersion? installed = state.value.installed;
    try {
      installed ??= await _installedVersion();
    } catch (error) {
      debugPrint('Could not read the app version: $error');
    }
    if (!_supported || installed == null) {
      state.value = AppUpdateState(AppUpdateStatus.unsupported, installed: installed);
      return;
    }
    state.value = AppUpdateState(AppUpdateStatus.checking, installed: installed);
    try {
      final response = await sendRequest(() => _client.get(Uri.parse('${ApiConfig.baseUrl}/app/version')));
      final data = readData(response);
      final release = data is Map ? AppRelease.fromJson(Map<String, dynamic>.from(data)) : null;
      _checkedAt = _now();
      state.value = release != null && release.build > installed.build
          ? AppUpdateState(AppUpdateStatus.available, installed: installed, release: release)
          : AppUpdateState(AppUpdateStatus.upToDate, installed: installed);
    } catch (error) {
      state.value = AppUpdateState(
        AppUpdateStatus.failed,
        installed: installed,
        error: error.toString().replaceFirst('Exception: ', ''),
      );
    }
  }

  static String _laterKey(int build) => 'kubo.update_later.$build';

  /// Whether to show the update popup now: an update is out, and it is
  /// required or was not put off with Later in the last [laterFor].
  Future<bool> shouldPrompt() async {
    final current = state.value;
    final release = current.release;
    if (current.status != AppUpdateStatus.available || release == null) return false;
    if (current.required) return true;
    final until = int.tryParse(await AppPreferences.instance.read(_laterKey(release.build)) ?? '');
    return until == null || _now().millisecondsSinceEpoch >= until;
  }

  /// Later: no popup for [release] for a while. Settings still offers it.
  Future<void> putOff(AppRelease release) =>
      AppPreferences.instance.write(_laterKey(release.build), '${_now().add(laterFor).millisecondsSinceEpoch}');

  /// Downloads [release]'s APK, telling [onProgress] how much has come:
  /// 0 to 1, or null while the size is unknown. Throws
  /// [AppUpdateException] when it fails, and when [cancel] stops it.
  Future<void> download(
    AppRelease release, {
    void Function(double? received)? onProgress,
    DownloadCancel? cancel,
  }) async {
    final file = File(await _installer.downloadPath());
    // A plain client: the link is signed, and S3 refuses one that also
    // carries the app's sign-in token.
    final client = _downloadClient();
    final done = Completer<void>();
    StreamSubscription<List<int>>? subscription;
    // Cancel ends the wait at once, even while the connection is stalled.
    cancel?._stop = () {
      subscription?.cancel();
      client.close();
      if (!done.isCompleted) done.completeError(const _Cancelled());
    };
    IOSink? sink;
    try {
      final response = await client.send(http.Request('GET', Uri.parse(release.downloadUrl))).timeout(apiTimeout);
      if (cancel?.isCancelled ?? false) throw const _Cancelled();
      if (response.statusCode != 200) {
        throw AppUpdateException(
          tr('The update could not be downloaded ({statusCode}). Please try again later.', {'statusCode': response.statusCode}),
        );
      }
      final total = response.contentLength;
      var received = 0;
      onProgress?.call(total == null || total <= 0 ? null : 0);
      final out = sink = file.openWrite();
      // Gives up when nothing has come for a while, however long the whole takes.
      subscription = response.stream.timeout(const Duration(seconds: 30)).listen(
        (chunk) {
          out.add(chunk);
          received += chunk.length;
          if (total != null && total > 0) onProgress?.call((received / total).clamp(0, 1).toDouble());
        },
        onError: (Object error) {
          if (!done.isCompleted) done.completeError(error);
        },
        onDone: () {
          if (!done.isCompleted) done.complete();
        },
        cancelOnError: true,
      );
      await done.future;
      await out.close();
      sink = null;
      if (total != null && total > 0 && received != total) throw const _Interrupted();
    } on AppUpdateException {
      rethrow;
    } catch (error) {
      if (cancel?.isCancelled ?? false) throw AppUpdateException(tr('Update cancelled.'));
      debugPrint('Update download failed: $error');
      throw AppUpdateException(tr('The update could not be downloaded. Check your internet connection and try again.'));
    } finally {
      // The stream is over by now: finished, failed (which cancels it), or
      // cancelled by Cancel, which does not wait for a stalled one to stop.
      cancel?._stop = null;
      await sink?.close();
      client.close();
    }
  }

  /// Opens Android's installer on the APK [download] saved.
  Future<void> install(AppRelease release) async {
    try {
      await _installer.install(release.build);
    } on PlatformException catch (error) {
      debugPrint('Update install refused: ${error.code}');
      throw AppUpdateException(switch (error.code) {
        'not_an_apk' || 'other_app' || 'older_build' =>
          tr('The downloaded file is not the right Kubo update. Please tell the Kubo team.'),
        _ => tr('Could not open the installer. Please try again.'),
      });
    }
  }
}

class _Interrupted implements Exception {
  const _Interrupted();
}

class _Cancelled implements Exception {
  const _Cancelled();
}
