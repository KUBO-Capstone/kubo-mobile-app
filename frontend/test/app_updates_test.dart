import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/app.dart' show KuboApp, kuboTheme;
import 'package:frontend/features/app_update/widgets/app_update_dialog.dart';
import 'package:frontend/features/app_update/widgets/app_version_tile.dart';
import 'package:frontend/shared/data/app_preferences.dart';
import 'package:frontend/shared/data/app_updates.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

// The app's own updates: whether a newer APK is out, the popup, the line in
// Account Settings, and the download handed to Android's installer.

Map<String, Object?> _release({int build = 3, int minimumBuild = 0, String notes = ''}) => {
      'version': '1.0.$build',
      'build': build,
      'minimumBuild': minimumBuild,
      'notes': notes,
      'downloadUrl': 'https://bucket.example/app/kubo.apk?X-Amz-Signature=abc',
    };

/// The server's answer to GET /api/app/version. (No expect() in here: a
/// screen test may be drawing a frame when it runs.)
http.Client _server(Object? data, {int status = 200}) => MockClient((request) async {
      if (!request.url.path.endsWith('/api/app/version')) return http.Response('{}', 404);
      return http.Response(jsonEncode({'success': status == 200, 'data': data, 'message': 'Down'}), status);
    });

/// Stands in for MainActivity: a real file to download to, and a record of
/// what the installer was asked to open.
class _FakeInstaller extends AppInstaller {
  _FakeInstaller(this.path, {this.refuseWith});

  final String path;
  final String? refuseWith;
  final List<int> installed = [];

  @override
  Future<String> downloadPath() async => path;

  @override
  Future<void> install(int build) async {
    if (refuseWith != null) throw PlatformException(code: refuseWith!);
    installed.add(build);
  }
}

/// The APK's bytes, in [chunks] pieces, with or without its size.
http.Client _apk(List<List<int>> chunks, {bool withLength = true, int status = 200, Completer<void>? holdLast}) =>
    MockClient.streaming((request, _) async {
      expect(request.headers.containsKey('Authorization'), isFalse, reason: 'S3 refuses a signed link that also carries a token');
      final total = chunks.fold<int>(0, (sum, chunk) => sum + chunk.length);
      Stream<List<int>> body() async* {
        for (var i = 0; i < chunks.length; i++) {
          if (i == chunks.length - 1 && holdLast != null) await holdLast.future;
          yield chunks[i];
        }
      }

      return http.StreamedResponse(body(), status, contentLength: withLength ? total : null);
    });

void main() {
  late Directory dir;
  late String apkPath;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('kubo_update_test');
    apkPath = '${dir.path}/kubo-update.apk';
  });

  tearDown(() async {
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  AppUpdates updates({
    http.Client? server,
    http.Client? download,
    AppInstaller? installer,
    int build = 2,
    DateTime Function()? now,
  }) =>
      AppUpdates(
        client: server ?? _server(_release()),
        downloadClient: download == null ? null : () => download,
        installedVersion: () async => (version: '1.0.$build', build: build),
        installer: installer ?? _FakeInstaller(apkPath),
        supported: true,
        now: now,
      );

  group('the check', () {
    test('a newer build on the server is an update', () async {
      final subject = updates(server: _server(_release(build: 3, notes: 'Faster')));
      await subject.check();
      final state = subject.state.value;
      expect(state.status, AppUpdateStatus.available);
      expect(state.installed, (version: '1.0.2', build: 2));
      expect(state.release!.version, '1.0.3');
      expect(state.release!.notes, 'Faster');
      expect(state.required, isFalse);
    });

    test('the same build, or no release on the server, is up to date', () async {
      final same = updates(server: _server(_release(build: 2)));
      await same.check();
      expect(same.state.value.status, AppUpdateStatus.upToDate);

      final none = updates(server: _server(null));
      await none.check();
      expect(none.state.value.status, AppUpdateStatus.upToDate);
    });

    test('below the minimum build, the update is required', () async {
      final subject = updates(server: _server(_release(build: 4, minimumBuild: 3)));
      await subject.check();
      expect(subject.state.value.required, isTrue);
    });

    test('a required update stays required while checking again and when that fails', () async {
      Object? answer = _release(build: 4, minimumBuild: 3);
      var status = 200;
      final subject = updates(server: MockClient((_) async =>
          http.Response(jsonEncode({'success': status == 200, 'data': answer, 'message': 'Down'}), status)));
      await subject.check();
      expect(subject.state.value.required, isTrue);

      status = 503;
      final again = subject.check();
      expect(subject.state.value.status, AppUpdateStatus.checking);
      expect(subject.state.value.required, isTrue, reason: 'the gate stays up while asking');
      await again;
      expect(subject.state.value.status, AppUpdateStatus.failed);
      expect(subject.state.value.required, isTrue, reason: 'and when asking fails');

      // Only the server can lift it.
      status = 200;
      answer = null;
      await subject.check();
      expect(subject.state.value.required, isFalse);
    });

    test('a server that does not answer is reported, with the version still known', () async {
      final subject = updates(server: _server(null, status: 503));
      await subject.check();
      expect(subject.state.value.status, AppUpdateStatus.failed);
      expect(subject.state.value.installed?.version, '1.0.2');
      expect(subject.state.value.error, 'Down');
    });

    test('on iPhone only the version is shown, without asking the server', () async {
      final subject = AppUpdates(
        client: MockClient((_) async => fail('no request on iPhone')),
        installedVersion: () async => (version: '1.0.2', build: 2),
        supported: false,
      );
      await subject.check();
      expect(subject.state.value.status, AppUpdateStatus.unsupported);
      expect(subject.state.value.installed?.version, '1.0.2');
    });

    test('returning to the app checks again only once the last check is old', () async {
      var asked = 0;
      var now = DateTime(2026, 12, 20, 8);
      final subject = AppUpdates(
        client: MockClient((_) async {
          asked++;
          return http.Response(jsonEncode({'success': true, 'data': null}), 200);
        }),
        installedVersion: () async => (version: '1.0.2', build: 2),
        supported: true,
        now: () => now,
      );
      await subject.checkIfStale();
      now = now.add(const Duration(hours: 1));
      await subject.checkIfStale();
      expect(asked, 1);
      now = now.add(AppUpdates.staleAfter);
      await subject.checkIfStale();
      expect(asked, 2);
    });
  });

  group('the popup', () {
    test('Later keeps it away for a day; a required update ignores Later', () async {
      var now = DateTime(2026, 12, 20, 8);
      final subject = updates(now: () => now);
      await subject.check();
      expect(await subject.shouldPrompt(), isTrue);
      await subject.putOff(subject.state.value.release!);
      expect(await subject.shouldPrompt(), isFalse);
      now = now.add(AppUpdates.laterFor);
      expect(await subject.shouldPrompt(), isTrue);

      final required = updates(server: _server(_release(build: 4, minimumBuild: 3)), now: () => now);
      await required.check();
      await required.putOff(required.state.value.release!);
      expect(await required.shouldPrompt(), isTrue);
    });

    test('nothing to offer, no popup', () async {
      final subject = updates(server: _server(null));
      await subject.check();
      expect(await subject.shouldPrompt(), isFalse);
    });
  });

  group('the download', () {
    test('saves the APK with progress, then opens the installer for that build', () async {
      final installer = _FakeInstaller(apkPath);
      final subject = updates(download: _apk([List.filled(60, 1), List.filled(40, 2)]), installer: installer);
      await subject.check();
      final release = subject.state.value.release!;
      final progress = <double?>[];
      final downloaded = await subject.download(release, onProgress: progress.add);
      expect(progress, [0, 0.6, 1.0]);
      expect(await File(apkPath).length(), 100);
      await subject.install(downloaded);
      expect(installer.installed, [3]);
    });

    test('each download asks for a fresh link, and installs what that link gave', () async {
      // The link from the check expires after an hour; by the time Update is
      // tapped the server may also have a newer build.
      var asked = 0;
      final server = MockClient((request) async {
        asked++;
        final release = {..._release(build: asked == 1 ? 3 : 4), 'downloadUrl': 'https://bucket.example/app/kubo.apk?signed=$asked'};
        return http.Response(jsonEncode({'success': true, 'data': release}), 200);
      });
      final fetched = <Uri>[];
      final download = MockClient.streaming((request, _) async {
        fetched.add(request.url);
        return http.StreamedResponse(Stream.value(List.filled(10, 1)), 200, contentLength: 10);
      });
      final installer = _FakeInstaller(apkPath);
      final subject = updates(server: server, download: download, installer: installer);
      await subject.check();
      final shown = subject.state.value.release!;
      expect(shown.build, 3);

      final first = await subject.download(shown);
      final retry = await subject.download(shown);
      expect(fetched.map((url) => url.queryParameters['signed']), ['2', '3']);
      expect(first.build, 4);
      await subject.install(retry);
      expect(installer.installed, [4]);
    });

    test('Cancel while the server has not started answering stops at once', () async {
      final never = MockClient.streaming((request, _) => Completer<http.StreamedResponse>().future);
      final subject = updates(download: never);
      await subject.check();
      final cancel = DownloadCancel();
      final download = subject.download(subject.state.value.release!, cancel: cancel);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      cancel.cancel();
      await expectLater(
        download.timeout(const Duration(seconds: 2)),
        throwsA(isA<AppUpdateException>().having((e) => e.message, 'message', 'Update cancelled.')),
      );
    });

    test('a phone that cannot save the file stops the download with a message', () async {
      // A folder where the file should go: writing to it fails.
      final subject = updates(download: _apk([List.filled(10, 1), List.filled(10, 2)]), installer: _FakeInstaller(dir.path));
      await subject.check();
      await expectLater(
        subject.download(subject.state.value.release!).timeout(const Duration(seconds: 5)),
        throwsA(isA<AppUpdateException>().having((e) => e.message, 'message', contains('could not be downloaded'))),
      );
    });

    test('without a size, progress is unknown but the download still completes', () async {
      final subject = updates(download: _apk([List.filled(10, 1)], withLength: false));
      await subject.check();
      final progress = <double?>[];
      await subject.download(subject.state.value.release!, onProgress: progress.add);
      expect(progress, [null]);
      expect(await File(apkPath).length(), 10);
    });

    test('an expired or missing link says so', () async {
      final subject = updates(download: _apk([utf8.encode('<Error>AccessDenied</Error>')], status: 403));
      await subject.check();
      expect(
        () => subject.download(subject.state.value.release!),
        throwsA(isA<AppUpdateException>().having((e) => e.message, 'message', contains('(403)'))),
      );
    });

    test('a download cut short is not handed to the installer', () async {
      final cut = MockClient.streaming((request, _) async =>
          http.StreamedResponse(Stream.value(List.filled(10, 1)), 200, contentLength: 100));
      final subject = updates(download: cut);
      await subject.check();
      expect(
        () => subject.download(subject.state.value.release!),
        throwsA(isA<AppUpdateException>().having((e) => e.message, 'message', contains('internet connection'))),
      );
    });

    test('Cancel stops it', () async {
      final hold = Completer<void>();
      final subject = updates(download: _apk([List.filled(10, 1), List.filled(10, 2)], holdLast: hold));
      await subject.check();
      final cancel = DownloadCancel();
      final download = subject.download(subject.state.value.release!, cancel: cancel, onProgress: (received) {
        if (received == 0.5) cancel.cancel();
      });
      await expectLater(download, throwsA(isA<AppUpdateException>().having((e) => e.message, 'message', 'Update cancelled.')));
      hold.complete();
    });

    test('a file that is not this app is refused before the installer opens', () async {
      final subject = updates(installer: _FakeInstaller(apkPath, refuseWith: 'other_app'));
      await subject.check();
      expect(
        () => subject.install(subject.state.value.release!),
        throwsA(isA<AppUpdateException>().having((e) => e.message, 'message', contains('not the right Kubo update'))),
      );
    });
  });

  group('on screen', () {
    Future<void> pumpHost(WidgetTester tester, Widget child) => tester.pumpWidget(
          MaterialApp(theme: kuboTheme(), home: Scaffold(body: child)),
        );

    testWidgets('Update downloads with progress and opens the installer', (tester) async {
      final installer = _FakeInstaller(apkPath);
      final hold = Completer<void>();
      final subject = updates(download: _apk([List.filled(50, 1), List.filled(50, 2)], holdLast: hold), installer: installer);
      await tester.runAsync(subject.check);
      final release = subject.state.value.release!;
      await pumpHost(tester, Builder(
        builder: (context) => TextButton(
          onPressed: () => showAppUpdateDialog(context, release: release, required: false, updates: subject),
          child: const Text('open'),
        ),
      ));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.text('Update available'), findsOneWidget);
      expect(find.text('Kubo 1.0.3 is ready to install.'), findsOneWidget);

      // The download writes a real file, so it runs on the real clock.
      Future<void> settleReal() async {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
        await tester.pump();
      }

      await tester.runAsync(() async => tester.tap(find.text('Update')));
      await settleReal();
      expect(find.text('Downloading… 50%'), findsOneWidget);
      expect(find.text('Cancel'), findsOneWidget);

      hold.complete();
      await settleReal();
      await settleReal();
      expect(installer.installed, [3]);
      expect(find.text('Finish the update in the installer. If you closed it, tap Install.'), findsOneWidget);

      // The installer was closed: Install opens it again without downloading.
      await tester.runAsync(() async => tester.tap(find.text('Install')));
      await settleReal();
      expect(installer.installed, [3, 3]);
    });

    testWidgets('Later closes it and puts the version off', (tester) async {
      final preferences = MemoryPreferences();
      AppPreferences.instance = preferences;
      final subject = updates();
      await tester.runAsync(subject.check);
      await pumpHost(tester, Builder(
        builder: (context) => TextButton(
          onPressed: () => showAppUpdateDialog(context, release: subject.state.value.release!, required: false, updates: subject),
          child: const Text('open'),
        ),
      ));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Later'));
      await tester.pumpAndSettle();
      expect(find.text('Update available'), findsNothing);
      expect(preferences.values.keys, contains('kubo.update_later.3'));
    });

    testWidgets('a required update has no Later and Back does not close it', (tester) async {
      final subject = updates(server: _server(_release(build: 4, minimumBuild: 3)));
      await tester.runAsync(subject.check);
      await pumpHost(tester, Builder(
        builder: (context) => TextButton(
          onPressed: () => showAppUpdateDialog(context, release: subject.state.value.release!, required: true, updates: subject),
          child: const Text('open'),
        ),
      ));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.text('Update required'), findsOneWidget);
      expect(find.text('Later'), findsNothing);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Update required'), findsOneWidget);
    });

    testWidgets('the popup comes up by itself; closed with Back, it stays away on returning', (tester) async {
      final navigatorKey = GlobalKey<NavigatorState>();
      AppUpdates.instance = updates();
      await tester.pumpWidget(MaterialApp(navigatorKey: navigatorKey, theme: kuboTheme(), home: const Scaffold()));

      // No files here: the fake server and preferences run on the test's clock.
      final launch = AppUpdatePrompt.check(navigatorKey);
      await tester.pumpAndSettle();
      expect(find.text('Update available'), findsOneWidget);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await launch;
      expect(find.text('Update available'), findsNothing);

      // Back in the app soon after: the check is recent and the version was put off.
      final returning = AppUpdatePrompt.check(navigatorKey, onlyIfStale: true);
      await tester.pumpAndSettle();
      await returning;
      expect(find.text('Update available'), findsNothing);
    });

    testWidgets('two checks finishing together, or Settings meanwhile, open one popup', (tester) async {
      final navigatorKey = GlobalKey<NavigatorState>();
      AppUpdates.instance = updates();
      await tester.pumpWidget(MaterialApp(navigatorKey: navigatorKey, theme: kuboTheme(), home: const Scaffold()));

      final launch = AppUpdatePrompt.check(navigatorKey);
      final returning = AppUpdatePrompt.check(navigatorKey);
      await tester.pumpAndSettle();
      expect(find.text('Update available'), findsOneWidget);

      final fromSettings = AppUpdatePrompt.show(navigatorKey.currentContext!, AppUpdates.instance.state.value.release!);
      await tester.pumpAndSettle();
      expect(find.text('Update available'), findsOneWidget);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await Future.wait([launch, returning, fromSettings]);
      expect(find.text('Update available'), findsNothing);
    });

    testWidgets('a required update covers every screen; what opens meanwhile goes underneath', (tester) async {
      final navigatorKey = GlobalKey<NavigatorState>();
      AppUpdates.instance = updates(server: _server(_release(build: 4, minimumBuild: 3)));
      var tapped = 0;
      await tester.pumpWidget(MaterialApp(
        navigatorKey: navigatorKey,
        theme: kuboTheme(),
        builder: (context, child) => RequiredUpdateGate(child: child!),
        home: const Scaffold(body: Text('home')),
      ));
      expect(find.text('Update required'), findsNothing);

      final launch = AppUpdatePrompt.check(navigatorKey);
      await tester.pumpAndSettle();
      await launch;
      expect(find.text('Update required'), findsOneWidget);
      expect(find.text('Later'), findsNothing);

      // A tapped notification or share link opens its screen underneath.
      navigatorKey.currentState!.push(MaterialPageRoute<void>(builder: (_) => const Scaffold(body: Text('chat'))));
      await tester.pumpAndSettle();
      expect(find.text('Update required'), findsOneWidget);

      // Logging out replaces every screen; the popup stays, and blocks taps.
      navigatorKey.currentState!.pushAndRemoveUntil(
        MaterialPageRoute<void>(
          builder: (_) => Scaffold(body: Align(alignment: Alignment.topLeft, child: TextButton(onPressed: () => tapped++, child: const Text('Log in')))),
        ),
        (_) => false,
      );
      await tester.pumpAndSettle();
      expect(find.text('Update required'), findsOneWidget);
      await tester.tap(find.text('Log in'), warnIfMissed: false);
      expect(tapped, 0);

      // Back does not take it away either.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Update required'), findsOneWidget);
    });

    testWidgets('opening Account Settings with an old check does not change the state mid-build', (tester) async {
      var now = DateTime(2026, 12, 21, 8);
      final subject = updates(server: _server(_release(build: 2)), now: () => now);
      AppUpdates.instance = subject;
      await tester.runAsync(subject.check);
      now = now.add(AppUpdates.staleAfter);
      // The gate listens to the state the tile's check changes.
      await tester.pumpWidget(MaterialApp(
        theme: kuboTheme(),
        builder: (context, child) => RequiredUpdateGate(child: child!),
        home: const Scaffold(body: AppVersionTile()),
      ));
      expect(tester.takeException(), isNull);
      await tester.pumpAndSettle();
      expect(find.text('Version 1.0.2 · Up to date'), findsOneWidget);
    });

    testWidgets('in the app, Back and the keyboard do not reach the screens under a required update', (tester) async {
      // Nothing to update at launch, so the screens can be used first.
      Object? answer;
      AppUpdates.instance = updates(server: MockClient((_) async => http.Response(jsonEncode({'success': true, 'data': answer}), 200)));
      await tester.pumpWidget(const KuboApp());
      await tester.pumpAndSettle();
      final withEmail = find.text('Continue with Email');
      await tester.ensureVisible(withEmail);
      await tester.tap(withEmail);
      await tester.pumpAndSettle();
      expect(find.byType(EditableText), findsWidgets);
      await tester.tap(find.byType(EditableText).first);
      await tester.pump();
      bool typing() => tester.state<EditableTextState>(find.byType(EditableText).first).widget.focusNode.hasFocus;
      expect(typing(), isTrue);

      // Then the server requires a newer build.
      answer = _release(build: 4, minimumBuild: 3);
      final check = AppUpdates.instance.check();
      await tester.pumpAndSettle();
      await check;
      expect(find.text('Update required'), findsOneWidget);
      expect(typing(), isFalse, reason: 'the field under the gate lost the keyboard');

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(EditableText), findsWidgets, reason: 'Back did not pop the screen under the gate');
      expect(find.text('Update required'), findsOneWidget);
    });

    testWidgets('Account Settings shows the version and whether it is the latest', (tester) async {
      final subject = updates(server: _server(_release(build: 2)));
      AppUpdates.instance = subject;
      await tester.runAsync(subject.check);
      await pumpHost(tester, const AppVersionTile());
      expect(find.text('Version 1.0.2 · Up to date'), findsOneWidget);

      final newer = updates(server: _server(_release(build: 3)));
      AppUpdates.instance = newer;
      await tester.runAsync(newer.check);
      await pumpHost(tester, const AppVersionTile(key: ValueKey('newer')));
      expect(find.text('Version 1.0.2 · Update available: 1.0.3'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Update'));
      await tester.pumpAndSettle();
      expect(find.text('Kubo 1.0.3 is ready to install.'), findsOneWidget);
    });
  });
}
