import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:packurbag/data/apk_updater.dart';
import 'package:packurbag/data/update_checker.dart';
import 'package:packurbag/providers/update_providers.dart';

import '../helpers/fake_api.dart';

const _url = 'https://github.com/Om-jannu/packurbag/releases/download/v1.5.0/packurbag.apk';

class _Platform implements ApkInstallerPlatform {
  // ignore: close_sinks, test fake lives for the whole test
  final status = StreamController<InstallStatus>.broadcast();
  InstallStatus? last;
  int lastQueries = 0;
  int installs = 0;

  /// Runs inside install(): Android answering before Dart is told "started".
  void Function()? onInstall;

  @override
  Future<bool> canInstall() async => true;
  @override
  Future<bool> openInstallSettings() async => true;
  @override
  Future<PlatformCheck> verify(String path, String? sha256) async =>
      const PlatformCheck(ok: true, code: 'ok');
  @override
  Future<PlatformCheck> install(String path, String? sha256) async {
    installs++;
    onInstall?.call();
    return const PlatformCheck(ok: true, code: 'ok');
  }

  @override
  Stream<InstallStatus> get statusStream => status.stream;
  @override
  Future<InstallStatus?> lastStatus() async {
    lastQueries++;
    return last;
  }
}

UpdateOffer _offer() {
  const asset = ReleaseAsset(
    name: 'packurbag.apk',
    url: _url,
    size: 4,
    sha256: 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
  );
  return const UpdateOffer(
    release: ReleaseInfo(version: '1.5.0', pageUrl: releasesPageUrl, notes: '', assets: [asset]),
    downloadUrl: _url,
    apkAsset: asset,
  );
}

const _cancelled = InstallStatus(status: 3, code: 'cancelled');
const _success = InstallStatus(status: 0, code: 'success');
const _storage = InstallStatus(status: 6, code: 'storage');

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  late Directory cache;
  late _Platform platform;
  late ProviderContainer container;

  ApkInstallState read() => container.read(apkInstallControllerProvider);
  ApkInstallController ctl() => container.read(apkInstallControllerProvider.notifier);

  Future<void> until(bool Function() ok) async {
    for (var i = 0; i < 100 && !ok(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    expect(ok(), isTrue);
  }

  setUp(() {
    ApkInstallController.waitTimeout = const Duration(milliseconds: 300);
    ApkInstallController.resumeGrace = const Duration(milliseconds: 50);
    cache = Directory.systemTemp.createTempSync('install_ctl_test');
    platform = _Platform();
    final adapter = FakeAdapter((o) async =>
        ResponseBody(Stream.value(Uint8List.fromList([1, 2, 3, 4])), 200));
    container = ProviderContainer(overrides: [
      apkUpdaterProvider.overrideWithValue(ApkUpdater(
        dio: Dio()..httpClientAdapter = adapter,
        platform: platform,
        cacheDir: () async => cache,
      )),
    ]);
    container.read(apkInstallControllerProvider);
  });

  tearDown(() {
    ApkInstallController.waitTimeout = const Duration(seconds: 90);
    ApkInstallController.resumeGrace = const Duration(seconds: 2);
    container.dispose();
    cache.deleteSync(recursive: true);
  });

  test('a status sent while the file is handed over is replayed', () async {
    platform.onInstall = () => platform.status.add(_success);
    await ctl().start(_offer());
    expect(read().phase, ApkInstallPhase.done);
  });

  test('a status that was missed is fetched from Android after start', () async {
    platform.last = _success;
    await ctl().start(_offer());
    expect(read().phase, ApkInstallPhase.done);
    expect(platform.lastQueries, greaterThan(0));
    expect(cache.listSync(recursive: true).whereType<File>(), isEmpty);
  });

  test('no status: after the timeout Install is offered again with a message', () async {
    await ctl().start(_offer());
    expect(read().phase, ApkInstallPhase.installing);
    await until(() => read().phase == ApkInstallPhase.failed);
    expect(read().message, contains('Android did not report a result'));
    expect(read().busy, isFalse);
    expect(cache.listSync(recursive: true).whereType<File>(), isEmpty);
  });

  test('resume while waiting asks Android, then offers Install', () async {
    await ctl().start(_offer());
    final before = platform.lastQueries;
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await until(() => read().phase == ApkInstallPhase.failed);
    expect(platform.lastQueries, greaterThan(before));
  });

  test('resume while waiting picks up the result Android has', () async {
    await ctl().start(_offer());
    platform.last = _storage;
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await until(() => read().phase == ApkInstallPhase.failed);
    expect(read().message, isNot(contains('did not report')));
  });

  test('resume when not waiting changes nothing', () async {
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await Future<void>.delayed(const Duration(milliseconds: 120));
    expect(read().phase, ApkInstallPhase.idle);
    expect(platform.lastQueries, 0);
  });

  test('cancel in Android, then Install again works', () async {
    await ctl().start(_offer());
    platform.status.add(_cancelled);
    await until(() => read().phase == ApkInstallPhase.idle);
    await ctl().start(_offer());
    expect(read().phase, ApkInstallPhase.installing);
    expect(platform.installs, 2);
    platform.status.add(_success);
    await until(() => read().phase == ApkInstallPhase.done);
  });

  test('a failure status gives a message and allows a retry', () async {
    await ctl().start(_offer());
    platform.status.add(_storage);
    await until(() => read().phase == ApkInstallPhase.failed);
    expect(read().message, isNotNull);
    await ctl().start(_offer());
    expect(platform.installs, 2);
    expect(read().phase, ApkInstallPhase.installing);
  });

  test('retry after a timeout works and an old late status is not applied', () async {
    await ctl().start(_offer());
    await until(() => read().phase == ApkInstallPhase.failed);
    await ctl().start(_offer());
    expect(read().phase, ApkInstallPhase.installing);
    platform.status.add(_cancelled);
    await until(() => read().phase == ApkInstallPhase.idle);
  });
}
