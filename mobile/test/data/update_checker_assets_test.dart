import 'package:flutter_test/flutter_test.dart';
import 'package:packurbag/data/update_checker.dart';

Map<String, Object?> _release(List<Map<String, Object?>> assets) => {
      'tag_name': 'v1.5.0',
      'html_url': 'https://github.com/Om-jannu/packurbag/releases/tag/v1.5.0',
      'body': '',
      'assets': assets,
    };

Map<String, Object?> _asset(String name, {Object? size, Object? digest, String? url}) => {
      'name': name,
      'browser_download_url':
          url ?? 'https://github.com/Om-jannu/packurbag/releases/download/v1.5.0/$name',
      'size': size,
      'digest': digest,
    };

void main() {
  final good = 'sha256:${'0123456789abcdef' * 4}';

  test('size and digest are read from the asset', () {
    final info = ReleaseInfo.tryParse(_release([
      _asset('packurbag.apk', size: 1234, digest: good),
    ]))!;
    final asset = info.assetFor(['arm64-v8a'])!;
    expect(asset.size, 1234);
    expect(asset.sha256, '0123456789abcdef' * 4);
    expect(asset.sha256Invalid, isFalse);
  });

  test('a missing digest is allowed and not invalid', () {
    final asset = ReleaseInfo.tryParse(_release([_asset('packurbag.apk', size: 5)]))!
        .assetFor(['arm64-v8a'])!;
    expect(asset.sha256, isNull);
    expect(asset.sha256Invalid, isFalse);
  });

  test('malformed digests are invalid', () {
    for (final bad in [
      'sha1:${'a' * 40}',
      'sha256:${'a' * 63}',
      'sha256:${'A' * 64}',
      'sha256:${'g' * 64}',
      ' sha256:${'a' * 64}',
      'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
      '',
      12,
    ]) {
      final asset = ReleaseInfo.tryParse(_release([_asset('packurbag.apk', size: 5, digest: bad)]))!
          .assetFor(['arm64-v8a'])!;
      expect(asset.sha256Invalid, isTrue, reason: '$bad');
      expect(asset.sha256, isNull, reason: '$bad');
    }
  });

  test('a bad size is dropped', () {
    for (final bad in [0, -3, '12', 1.5]) {
      final asset = ReleaseInfo.tryParse(_release([_asset('packurbag.apk', size: bad)]))!
          .assetFor(['arm64-v8a'])!;
      expect(asset.size, isNull, reason: '$bad');
    }
  });

  test('assetFor follows the ABI order and the host allow-list', () {
    final info = ReleaseInfo.tryParse(_release([
      _asset('packurbag.apk'),
      _asset('packurbag-armeabi-v7a.apk'),
      _asset('packurbag-x86_64.apk', url: 'https://evil.example/packurbag-x86_64.apk'),
    ]))!;
    expect(info.assetFor(['armeabi-v7a', 'arm64-v8a'])!.name, 'packurbag-armeabi-v7a.apk');
    expect(info.assetFor(['x86_64']), isNull);
    expect(info.assetFor(['mips']), isNull);
    expect(info.assetFor(const []), isNull);
    expect(info.downloadUrl(['x86_64']), info.pageUrl);
  });

  test('the allow-list refuses other hosts, http, user info and lookalikes', () {
    expect(isAllowedDownloadUrl('https://github.com/a'), isTrue);
    expect(isAllowedDownloadUrl('https://objects.githubusercontent.com/a'), isTrue);
    expect(isAllowedDownloadUrl('http://github.com/a'), isFalse);
    expect(isAllowedDownloadUrl('https://evil.example/a'), isFalse);
    expect(isAllowedDownloadUrl('https://github.com.evil.example/a'), isFalse);
    expect(isAllowedDownloadUrl('https://evilgithubusercontent.com/a'), isFalse);
    expect(isAllowedDownloadUrl('https://user:pw@github.com/a'), isFalse);
    expect(isAllowedDownloadUrl(null), isFalse);
  });
}
