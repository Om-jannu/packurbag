import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:packurbag/data/update_checker.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/fake_api.dart';

Map<String, Object?> release({
  String tag = 'v1.5.0',
  String body = 'Notes',
  List<Map<String, String>>? assets,
  Object? htmlUrl = 'https://github.com/Om-jannu/packurbag/releases/tag/v1.5.0',
}) =>
    {
      'tag_name': tag,
      'html_url': htmlUrl,
      'body': body,
      'draft': false,
      'prerelease': false,
      'assets': assets ??
          [
            {
              'name': 'packurbag.apk',
              'browser_download_url':
                  'https://github.com/Om-jannu/packurbag/releases/download/v1.5.0/packurbag.apk',
            },
            {
              'name': 'packurbag-armeabi-v7a.apk',
              'browser_download_url':
                  'https://github.com/Om-jannu/packurbag/releases/download/v1.5.0/packurbag-armeabi-v7a.apk',
            },
            {
              'name': 'packurbag-x86_64.apk',
              'browser_download_url':
                  'https://objects.githubusercontent.com/x/packurbag-x86_64.apk',
            },
          ],
    };

void main() {
  group('version compare', () {
    test('equal versions are not newer', () {
      expect(isNewerVersion('1.4.0', '1.4.0'), isFalse);
      expect(isNewerVersion('1.4', '1.4.0'), isFalse);
    });
    test('newer patch, minor and major', () {
      expect(isNewerVersion('1.4.1', '1.4.0'), isTrue);
      expect(isNewerVersion('1.5.0', '1.4.9'), isTrue);
      expect(isNewerVersion('2.0.0', '1.99.99'), isTrue);
      expect(isNewerVersion('1.10.0', '1.9.0'), isTrue);
    });
    test('older is not newer', () {
      expect(isNewerVersion('1.3.9', '1.4.0'), isFalse);
    });
    test('v prefix, suffixes and missing parts', () {
      expect(parseVersion('v1.5.0'), [1, 5, 0]);
      expect(parseVersion('1.5.0-beta.2'), [1, 5, 0]);
      expect(parseVersion('1.5.0+7'), [1, 5, 0]);
      expect(parseVersion('v2'), [2, 0, 0]);
      expect(isNewerVersion('v1.5.0', '1.4.0+5'), isTrue);
      expect(isNewerVersion('1.5.0-rc1', '1.5.0'), isFalse);
    });
    test('malformed values are ignored', () {
      for (final bad in ['', 'latest', '1.x.0', '1.2.3.4', '.1', '1..2', 'v', '-1.0.0', null]) {
        expect(parseVersion(bad), isNull, reason: '$bad');
        expect(isNewerVersion(bad, '1.0.0'), isFalse);
        expect(isNewerVersion('9.0.0', bad), isFalse);
      }
    });
  });

  group('url allow-list', () {
    test('accepts https GitHub hosts only', () {
      expect(isAllowedDownloadUrl('https://github.com/a/b/releases/download/v1/x.apk'), isTrue);
      expect(isAllowedDownloadUrl('https://objects.githubusercontent.com/x'), isTrue);
      expect(isAllowedDownloadUrl('https://release-assets.githubusercontent.com/x'), isTrue);
    });
    test('rejects everything else', () {
      for (final bad in [
        'http://github.com/x',
        'https://evil.example/github.com',
        'https://github.com.evil.example/x',
        'https://evilgithub.com/x',
        'https://evilgithubusercontent.com/x',
        'https://github.com@evil.example/x',
        'https://user:pw@github.com/x',
        'javascript:alert(1)',
        'intent://github.com#Intent;end',
        'file:///sdcard/x.apk',
        '',
        null,
      ]) {
        expect(isAllowedDownloadUrl(bad), isFalse, reason: '$bad');
      }
    });
  });

  group('release parsing and asset choice', () {
    test('parses a release', () {
      final r = ReleaseInfo.tryParse(release())!;
      expect(r.version, '1.5.0');
      expect(r.assets, hasLength(3));
      expect(r.notes, 'Notes');
    });
    test('rejects drafts, prereleases and junk', () {
      expect(ReleaseInfo.tryParse({...release(), 'draft': true}), isNull);
      expect(ReleaseInfo.tryParse({...release(), 'prerelease': true}), isNull);
      expect(ReleaseInfo.tryParse(release(tag: 'nightly')), isNull);
      expect(ReleaseInfo.tryParse('x'), isNull);
      expect(ReleaseInfo.tryParse(null), isNull);
      expect(ReleaseInfo.tryParse({'tag_name': 5}), isNull);
    });
    test('picks the APK for the CPU', () {
      final r = ReleaseInfo.tryParse(release())!;
      expect(r.downloadUrl(['arm64-v8a', 'armeabi-v7a']), endsWith('/packurbag.apk'));
      expect(r.downloadUrl(['armeabi-v7a']), endsWith('/packurbag-armeabi-v7a.apk'));
      expect(r.downloadUrl(['x86_64', 'x86']),
          'https://objects.githubusercontent.com/x/packurbag-x86_64.apk');
    });
    test('uses the first supported ABI that has an asset', () {
      final r = ReleaseInfo.tryParse(release(assets: [
        {
          'name': 'packurbag-armeabi-v7a.apk',
          'browser_download_url': 'https://github.com/o/r/releases/download/v1/a.apk',
        },
      ]))!;
      expect(r.downloadUrl(['arm64-v8a', 'armeabi-v7a']), endsWith('/a.apk'));
    });
    test('falls back to the release page', () {
      final r = ReleaseInfo.tryParse(release())!;
      expect(r.downloadUrl(['mips']), r.pageUrl);
      expect(r.downloadUrl([]), r.pageUrl);
      expect(ReleaseInfo.tryParse(release(assets: []))!.downloadUrl(['arm64-v8a']),
          'https://github.com/Om-jannu/packurbag/releases/tag/v1.5.0');
    });
    test('never returns an asset on another host', () {
      final r = ReleaseInfo.tryParse(release(assets: [
        {'name': 'packurbag.apk', 'browser_download_url': 'https://evil.example/packurbag.apk'},
      ]))!;
      expect(r.downloadUrl(['arm64-v8a']), r.pageUrl);
    });
    test('a foreign html_url falls back to the releases page', () {
      final r = ReleaseInfo.tryParse(release(htmlUrl: 'https://evil.example/x', assets: []))!;
      expect(r.downloadUrl(['arm64-v8a']), releasesPageUrl);
    });
    test('notes are trimmed to a sensible length', () {
      final r = ReleaseInfo.tryParse(release(body: '${'a' * 5000}\r\n\r\n\r\n\r\nend'))!;
      expect(r.notes.length, maxReleaseNotesLength + 1);
      expect(r.notes, endsWith('…'));
      expect(ReleaseInfo.tryParse(release(body: 'a\r\n\n\n\n\nb'))!.notes, 'a\n\nb');
    });
  });

  group('UpdateChecker', () {
    var now = DateTime(2026, 12, 1, 9);
    late FakeAdapter adapter;
    var installed = '1.4.0';

    UpdateChecker build({List<String> abis = const ['arm64-v8a']}) => UpdateChecker(
          dio: Dio()..httpClientAdapter = adapter,
          installedVersion: () async => installed,
          supportedAbis: () async => abis,
          now: () => now,
        );

    setUp(() {
      now = DateTime(2026, 12, 1, 9);
      installed = '1.4.0';
      setUpStorage();
      adapter = FakeAdapter((o) async => json(200, release()));
    });

    test('offers a newer release with the right APK and calls the API correctly', () async {
      final offer = await build().checkIfDue();
      expect(offer!.release.version, '1.5.0');
      expect(offer.downloadUrl, endsWith('/packurbag.apk'));
      expect(adapter.requests.single.path, latestReleaseUrl);
      expect(adapter.requests.single.method, 'GET');
    });

    test('says nothing when up to date', () async {
      installed = '1.5.0';
      expect(await build().checkIfDue(), isNull);
    });

    test('checks at most once in 24 hours', () async {
      final checker = build();
      expect(await checker.checkIfDue(), isNotNull);
      now = now.add(const Duration(hours: 23, minutes: 59));
      expect(await checker.checkIfDue(), isNull);
      expect(adapter.requests, hasLength(1));
      now = now.add(const Duration(minutes: 2));
      expect(await checker.checkIfDue(), isNotNull);
      expect(adapter.requests, hasLength(2));
    });

    test('a clock set back does not stall the check', () async {
      final checker = build();
      await checker.checkIfDue();
      now = now.subtract(const Duration(days: 3));
      await checker.checkIfDue();
      expect(adapter.requests, hasLength(2));
    });

    test('a failed check is silent and does not use up the day', () async {
      adapter.handler = unreachable;
      final checker = build();
      expect(await checker.checkIfDue(), isNull);
      adapter.handler = (o) async => json(200, release());
      expect(await checker.checkIfDue(), isNotNull);
    });

    test('server errors and junk are swallowed', () async {
      adapter.handler = (o) async => json(403, {'message': 'rate limit'});
      expect(await build().checkIfDue(), isNull);
      adapter.handler = (o) async => json(200, {'oops': true});
      expect(await build().checkIfDue(), isNull);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.containsKey(updateLastCheckKey), isFalse);
    });

    test('a skipped version never shows again, a newer one does', () async {
      final checker = build();
      await checker.skipVersion('1.5.0');
      expect(await checker.checkIfDue(), isNull);
      now = now.add(const Duration(days: 2));
      expect(await checker.checkIfDue(), isNull);
      now = now.add(const Duration(days: 2));
      adapter.handler = (o) async => json(200, release(tag: 'v1.5.1'));
      expect((await checker.checkIfDue())!.release.version, '1.5.1');
    });

    test('the manual check ignores the throttle and the skipped version', () async {
      final checker = build();
      await checker.skipVersion('1.5.0');
      await checker.checkIfDue();
      final result = await checker.checkNow();
      expect(result.outcome, UpdateOutcome.available);
      expect(result.offer!.release.version, '1.5.0');
      expect(adapter.requests, hasLength(2));
    });

    test('the manual check reports up to date and unreachable', () async {
      installed = '1.5.0';
      expect((await build().checkNow()).outcome, UpdateOutcome.upToDate);
      adapter.handler = unreachable;
      expect((await build().checkNow()).outcome, UpdateOutcome.unreachable);
    });
  });
}
