import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:packurbag/data/apk_updater.dart';
import 'package:packurbag/data/update_checker.dart';
import 'package:packurbag/providers/update_providers.dart';
import 'package:packurbag/widgets/update_install_button.dart';

import '../helpers/fake_api.dart';

const _url = 'https://github.com/Om-jannu/packurbag/releases/download/v1.5.0/packurbag.apk';

class _Platform implements ApkInstallerPlatform {
  bool allowed = true;
  PlatformCheck verifyResult = const PlatformCheck(ok: true, code: 'ok');
  int settingsOpened = 0;
  // ignore: close_sinks, test fake lives for the whole test
  final status = StreamController<InstallStatus>.broadcast();
  InstallStatus? last;
  int lastQueries = 0;
  int installs = 0;
  // Called inside install(), like Android answering before Dart is told.
  void Function()? onInstall;

  @override
  Future<bool> canInstall() async => allowed;
  @override
  Future<bool> openInstallSettings() async {
    settingsOpened++;
    return true;
  }

  @override
  Future<PlatformCheck> verify(String path, String? sha256) async => verifyResult;
  @override
  Future<PlatformCheck> install(String path, String? sha256) async {
    installs++;
    onInstall?.call();
    return const PlatformCheck(ok: true, code: 'ok');
  }

  @override
  Future<InstallStatus?> lastStatus() async {
    lastQueries++;
    return last;
  }
  @override
  Stream<InstallStatus> get statusStream => status.stream;
}

UpdateOffer _offer({bool withApk = true}) {
  const asset = ReleaseAsset(name: 'packurbag.apk', url: _url, size: 4, sha256: 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa');
  return UpdateOffer(
    release: const ReleaseInfo(
      version: '1.5.0',
      pageUrl: releasesPageUrl,
      notes: '',
      assets: [asset],
    ),
    downloadUrl: _url,
    apkAsset: withApk ? asset : null,
  );
}

void main() {
  late Directory cache;
  late _Platform platform;
  late Completer<void> release;

  Future<ProviderContainer> pump(WidgetTester tester, UpdateOffer offer) async {
    cache = Directory.systemTemp.createTempSync('install_button_test');
    addTearDown(() => cache.deleteSync(recursive: true));
    platform = _Platform();
    release = Completer<void>();
    final adapter = FakeAdapter((o) async {
      await release.future;
      return ResponseBody(Stream.value(Uint8List.fromList([1, 2, 3, 4])), 200);
    });
    final container = ProviderContainer(overrides: [
      apkUpdaterProvider.overrideWithValue(ApkUpdater(
        dio: Dio()..httpClientAdapter = adapter,
        platform: platform,
        cacheDir: () async => cache,
      )),
    ]);
    addTearDown(container.dispose);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp(home: Scaffold(body: UpdateInstallButton(offer: offer))),
    ));
    return container;
  }

  testWidgets('shows nothing without an APK for this phone', (tester) async {
    await pump(tester, _offer(withApk: false));
    expect(find.text('Install'), findsNothing);
  });

  testWidgets('downloads, checks, then waits for Android', (tester) async {
    await pump(tester, _offer());
    await tester.runAsync(() async {
      await tester.tap(find.text('Install'));
      await Future<void>.delayed(const Duration(milliseconds: 150));
    });
    await tester.pump();
    expect(find.byKey(const Key('installProgress')), findsOneWidget);
    expect(find.text('Cancel'), findsOneWidget);
    await tester.runAsync(() async {
      release.complete();
      await Future<void>.delayed(const Duration(milliseconds: 400));
    });
    await tester.pump();
    expect(find.text('Waiting for Android…'), findsOneWidget);
  });

  testWidgets('cancel returns to the Install button', (tester) async {
    await pump(tester, _offer());
    await tester.runAsync(() async {
      await tester.tap(find.text('Install'));
      await Future<void>.delayed(const Duration(milliseconds: 150));
    });
    await tester.pump();
    await tester.tap(find.text('Cancel'));
    await tester.runAsync(() async {
      release.complete();
      await Future<void>.delayed(const Duration(milliseconds: 400));
    });
    await tester.pump();
    expect(find.text('Install'), findsOneWidget);
    expect(find.byKey(const Key('installProgress')), findsNothing);
  });

  testWidgets('guides the user to the Install unknown apps setting', (tester) async {
    await pump(tester, _offer());
    platform.allowed = false;
    await tester.runAsync(() async {
      await tester.tap(find.text('Install'));
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
    await tester.pumpAndSettle();
    expect(find.textContaining('Install unknown apps'), findsOneWidget);
    await tester.runAsync(() async {
      await tester.tap(find.text('Open settings'));
      await Future<void>.delayed(const Duration(milliseconds: 150));
    });
    await tester.pumpAndSettle();
    expect(platform.settingsOpened, 1);
    expect(find.text('Install'), findsOneWidget);
  });

  testWidgets('a refused file shows the reason and keeps Install', (tester) async {
    final container = await pump(tester, _offer());
    platform.verifyResult = const PlatformCheck(ok: false, code: 'signature_mismatch');
    await tester.runAsync(() async {
      await tester.tap(find.text('Install'));
      await Future<void>.delayed(const Duration(milliseconds: 150));
    });
    await tester.pump();
    await tester.runAsync(() async {
      release.complete();
      for (var i = 0; i < 50; i++) {
        if (container.read(apkInstallControllerProvider).phase != ApkInstallPhase.downloading) break;
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
    });
    await tester.pump();
    await tester.pump();
    expect(find.textContaining("isn't signed by Packurbag's release key"), findsOneWidget);
    expect(find.text('Install'), findsOneWidget);
  });

  testWidgets('the user declining in Android returns to Install', (tester) async {
    await pump(tester, _offer());
    await tester.runAsync(() async {
      await tester.tap(find.text('Install'));
      await Future<void>.delayed(const Duration(milliseconds: 150));
    });
    await tester.pump();
    await tester.runAsync(() async {
      release.complete();
      await Future<void>.delayed(const Duration(milliseconds: 400));
      platform.status.add(const InstallStatus(status: 3, code: 'cancelled'));
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
    await tester.pump();
    expect(find.text('Install'), findsOneWidget);
    expect(cache.listSync(recursive: true).whereType<File>(), isEmpty);
  });
}
