import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:packurbag/data/apk_updater.dart';
import 'package:packurbag/data/update_checker.dart';

import '../helpers/fake_api.dart';

const _apkUrl = 'https://github.com/Om-jannu/packurbag/releases/download/v1.5.0/packurbag.apk';
final _hash = 'a' * 64;

class _FakePlatform implements ApkInstallerPlatform {
  bool allowed = true;
  PlatformCheck verifyResult = const PlatformCheck(ok: true, code: 'ok');
  PlatformCheck installResult = const PlatformCheck(ok: true, code: 'ok');
  final calls = <String>[];
  bool? fileExistedAtInstall;
  String? lastSha;

  @override
  Future<bool> canInstall() async => allowed;
  @override
  Future<bool> openInstallSettings() async => true;
  @override
  Future<PlatformCheck> verify(String path, String? sha256) async {
    calls.add('verify');
    lastSha = sha256;
    return verifyResult;
  }

  @override
  Future<PlatformCheck> install(String path, String? sha256) async {
    calls.add('install');
    fileExistedAtInstall = File(path).existsSync();
    return installResult;
  }

  @override
  Stream<InstallStatus> get statusStream => const Stream.empty();

  @override
  Future<InstallStatus?> lastStatus() async => null;
}

ResponseBody _body(List<int> bytes, {int status = 200, Map<String, List<String>>? headers}) =>
    ResponseBody(Stream.value(Uint8List.fromList(bytes)), status, headers: headers ?? {});

ResponseBody _redirect(String to, [int status = 302]) => ResponseBody(
      const Stream<Uint8List>.empty(),
      status,
      headers: {'location': [to]},
    );

UpdateOffer _offer({
  int? size = 10,
  String? sha256,
  bool noDigest = false,
  bool invalid = false,
  String url = _apkUrl,
}) {
  final asset = ReleaseAsset(
    name: 'packurbag.apk',
    url: url,
    size: size,
    sha256: noDigest ? null : (sha256 ?? _hash),
    sha256Invalid: invalid,
  );
  return UpdateOffer(
    release: ReleaseInfo(
      version: '1.5.0',
      pageUrl: releasesPageUrl,
      notes: '',
      assets: [asset],
    ),
    downloadUrl: url,
    apkAsset: asset,
  );
}

void main() {
  late Directory cache;
  late _FakePlatform platform;
  late FakeAdapter adapter;

  ApkUpdater updater(Future<ResponseBody> Function(RequestOptions) handler) {
    adapter = FakeAdapter(handler);
    return ApkUpdater(
      dio: Dio()..httpClientAdapter = adapter,
      platform: platform,
      cacheDir: () async => cache,
    );
  }

  Directory updates() => Directory('${cache.path}/$updatesDirName');
  List<FileSystemEntity> leftovers() => updates().existsSync() ? updates().listSync() : [];

  setUp(() {
    cache = Directory.systemTemp.createTempSync('apk_updater_test');
    platform = _FakePlatform();
  });
  tearDown(() => cache.deleteSync(recursive: true));

  test('happy path: verify, then install, with the digest; file kept for Android', () async {
    final u = updater((o) async => _body(List.filled(10, 1)));
    final progress = <double>[];
    final result = await u.install(
      _offer(sha256: _hash),
      onProgress: progress.add,
    );
    expect(result.kind, UpdateInstallKind.started);
    expect(platform.calls, ['verify', 'install']);
    expect(platform.lastSha, _hash);
    expect(platform.fileExistedAtInstall, isTrue);
    expect(progress.last, 1.0);
    // The file stays until Android reports back, then cleanUp removes it.
    expect(leftovers(), hasLength(1));
    await u.cleanUp();
    expect(leftovers(), isEmpty);
  });

  test('a redirect to another host is refused', () async {
    final u = updater((o) async => _redirect('https://evil.example/packurbag.apk'));
    final result = await u.install(_offer());
    expect(result.kind, UpdateInstallKind.blockedHost);
    expect(platform.calls, isEmpty);
    expect(adapter.requests, hasLength(1));
    expect(leftovers(), isEmpty);
  });

  test('a redirect to http is refused', () async {
    final u = updater((o) async => _redirect('http://objects.githubusercontent.com/a.apk'));
    expect((await u.install(_offer())).kind, UpdateInstallKind.blockedHost);
    expect(platform.calls, isEmpty);
  });

  test('a redirect to a lookalike host is refused', () async {
    final u = updater((o) async => _redirect('https://githubusercontent.com.evil.example/a'));
    expect((await u.install(_offer())).kind, UpdateInstallKind.blockedHost);
  });

  test('a redirect to GitHub download hosts is followed', () async {
    final u = updater((o) async {
      if (o.uri.host == 'github.com') {
        return _redirect('https://objects.githubusercontent.com/x/packurbag.apk');
      }
      return _body(List.filled(10, 2));
    });
    final result = await u.install(_offer());
    expect(result.kind, UpdateInstallKind.started);
    expect(adapter.requests, hasLength(2));
  });

  test('a relative redirect stays on the same allowed host', () async {
    final u = updater((o) async {
      if (o.uri.path.endsWith('packurbag.apk')) return _redirect('/other/file.apk');
      return _body(List.filled(10, 2));
    });
    expect((await u.install(_offer())).kind, UpdateInstallKind.started);
  });

  test('more than five redirects are refused', () async {
    var n = 0;
    final u = updater((o) async => _redirect('https://github.com/hop/${n++}'));
    final result = await u.install(_offer());
    expect(result.kind, UpdateInstallKind.blockedHost);
    expect(adapter.requests.length, maxDownloadRedirects + 1);
    expect(platform.calls, isEmpty);
  });

  test('a download link that is not https or not GitHub is refused', () async {
    final u = updater((o) async => _body(List.filled(10, 1)));
    expect(
      (await u.install(_offer(url: 'http://github.com/a.apk'))).kind,
      UpdateInstallKind.blockedHost,
    );
    expect(
      (await u.install(_offer(url: 'https://evil.example/a.apk'))).kind,
      UpdateInstallKind.blockedHost,
    );
    expect(adapter.requests, isEmpty);
  });

  test('a body larger than the declared size is aborted', () async {
    final u = updater((o) async => _body(List.filled(11, 1)));
    final result = await u.install(_offer(size: 10));
    expect(result.kind, UpdateInstallKind.tooLarge);
    expect(platform.calls, isEmpty);
    expect(leftovers(), isEmpty);
  });

  test('a body smaller than the declared size is refused', () async {
    final u = updater((o) async => _body(List.filled(9, 1)));
    expect((await u.install(_offer(size: 10))).kind, UpdateInstallKind.network);
    expect(platform.calls, isEmpty);
    expect(leftovers(), isEmpty);
  });

  test('a declared size above the cap or a missing size is refused without a request', () async {
    final u = updater((o) async => _body(List.filled(10, 1)));
    expect((await u.install(_offer(size: maxApkBytes + 1))).kind, UpdateInstallKind.tooLarge);
    expect((await u.install(_offer(size: null))).kind, UpdateInstallKind.tooLarge);
    expect(adapter.requests, isEmpty);
  });

  test('an asset without a digest is refused without a request', () async {
    final u = updater((o) async => _body(List.filled(10, 1)));
    expect((await u.install(_offer(noDigest: true))).kind, UpdateInstallKind.digestMismatch);
    expect(adapter.requests, isEmpty);
    expect(platform.calls, isEmpty);
  });
  test('a malformed digest is refused without a request', () async {
    final u = updater((o) async => _body(List.filled(10, 1)));
    expect((await u.install(_offer(invalid: true))).kind, UpdateInstallKind.digestMismatch);
    expect(adapter.requests, isEmpty);
  });

  test('a failed native verify deletes the file and never installs', () async {
    platform.verifyResult = const PlatformCheck(ok: false, code: 'signature_mismatch');
    final u = updater((o) async => _body(List.filled(10, 1)));
    final result = await u.install(_offer());
    expect(result.kind, UpdateInstallKind.notVerified);
    expect(result.code, 'signature_mismatch');
    expect(result.message, contains("isn't signed by Packurbag's release key"));
    expect(platform.calls, ['verify']);
    expect(leftovers(), isEmpty);
  });

  test('every native failure code maps to a refusal', () async {
    for (final code in ['not_in_cache', 'too_large', 'unreadable', 'wrong_package', 'not_newer']) {
      platform
        ..calls.clear()
        ..verifyResult = PlatformCheck(ok: false, code: code);
      final u = updater((o) async => _body(List.filled(10, 1)));
      final result = await u.install(_offer());
      expect(result.kind, UpdateInstallKind.notVerified, reason: code);
      expect(platform.calls, ['verify'], reason: code);
      expect(leftovers(), isEmpty, reason: code);
    }
  });

  test('a native digest mismatch is a hard failure', () async {
    platform.verifyResult = const PlatformCheck(ok: false, code: 'digest_mismatch');
    final u = updater((o) async => _body(List.filled(10, 1)));
    expect((await u.install(_offer(sha256: _hash))).kind, UpdateInstallKind.digestMismatch);
    expect(platform.calls, ['verify']);
    expect(leftovers(), isEmpty);
  });

  test('an install call that refuses deletes the file', () async {
    platform.installResult = const PlatformCheck(ok: false, code: 'signature_mismatch');
    final u = updater((o) async => _body(List.filled(10, 1)));
    final result = await u.install(_offer());
    expect(result.kind, UpdateInstallKind.notVerified);
    expect(platform.calls, ['verify', 'install']);
    expect(leftovers(), isEmpty);
  });

  test('needsPermission when installs are not allowed, before any download', () async {
    platform.allowed = false;
    final u = updater((o) async => _body(List.filled(10, 1)));
    expect((await u.install(_offer())).kind, UpdateInstallKind.needsPermission);
    expect(adapter.requests, isEmpty);
  });

  test('cancel stops the download and deletes the partial file', () async {
    final token = CancelToken();
    final u = updater((o) async {
      final controller = StreamController<Uint8List>();
      controller.add(Uint8List.fromList(List.filled(5, 1)));
      Future<void>.delayed(const Duration(milliseconds: 20), () {
        token.cancel();
        controller.add(Uint8List.fromList(List.filled(5, 1)));
        controller.close();
      });
      return ResponseBody(controller.stream, 200);
    });
    final result = await u.install(_offer(), cancelToken: token);
    expect(result.kind, UpdateInstallKind.cancelled);
    expect(platform.calls, isEmpty);
    expect(leftovers(), isEmpty);
  });

  test('a network error is reported as network', () async {
    final u = updater(unreachable);
    final result = await u.install(_offer());
    expect(result.kind, UpdateInstallKind.network);
    expect(result.message, contains('Check your connection'));
    expect(leftovers(), isEmpty);
  });

  test('a non-success status is a network failure', () async {
    final u = updater((o) async => json(404, {'message': 'Not Found'}));
    expect((await u.install(_offer())).kind, UpdateInstallKind.network);
  });

  test('storage errors map to the storage message', () async {
    final u = ApkUpdater(
      dio: Dio()..httpClientAdapter = FakeAdapter((o) async => _body(List.filled(10, 1))),
      platform: platform,
      // A file where the folder should be makes creating the folder fail.
      cacheDir: () async {
        final blocker = File('${cache.path}/blocker')..writeAsStringSync('x');
        return Directory(blocker.path);
      },
    );
    final result = await u.install(_offer());
    expect(result.kind, UpdateInstallKind.storage);
    expect(result.message, 'Not enough storage to download the update.');
  });

  test('the sweep removes stale files', () async {
    updates().createSync(recursive: true);
    File('${updates().path}/old.apk').writeAsStringSync('x');
    File('${updates().path}/old.apk.part').writeAsStringSync('x');
    final u = updater((o) async => _body(const []));
    await u.sweep();
    expect(leftovers(), isEmpty);
  });

  test('a new attempt sweeps files left by a killed run first', () async {
    updates().createSync(recursive: true);
    File('${updates().path}/stale.apk').writeAsStringSync('x');
    final u = updater((o) async => _body(List.filled(10, 1)));
    await u.install(_offer());
    final names = leftovers().map((e) => e.path.split('/').last).toList();
    expect(names, ['packurbag-1.5.0.apk']);
  });
}
