import 'package:dio/dio.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Where the app asks whether a newer release exists. Packurbag is only
/// distributed as APKs on GitHub Releases, so the app checks itself. The
/// request carries no account data; GitHub sees the phone's IP address like
/// it would for any website visit.
const latestReleaseUrl =
    'https://api.github.com/repos/Om-jannu/packurbag/releases/latest';

/// Opened when the release has no APK for this phone, or the CPU is unknown.
const releasesPageUrl = 'https://github.com/Om-jannu/packurbag/releases/latest';

/// SharedPreferences key: milliseconds since epoch of the last good check.
const updateLastCheckKey = 'update_last_check_ms';

/// SharedPreferences key: a version the user chose to skip.
const updateSkippedVersionKey = 'update_skipped_version';

/// The automatic check runs at most this often. The manual one ignores it.
const updateCheckInterval = Duration(hours: 24);

/// Longest release note kept and shown, in characters.
const maxReleaseNotesLength = 1500;

/// APK file name for each CPU ABI, as attached to the release.
const apkNameByAbi = {
  'arm64-v8a': 'packurbag.apk',
  'armeabi-v7a': 'packurbag-armeabi-v7a.apk',
  'x86_64': 'packurbag-x86_64.apk',
};

final _digits = RegExp(r'^\d{1,9}$');

/// Reads a version such as `v1.5.0`, `1.5` or `1.5.0-beta+3` as
/// [major, minor, patch]. A leading `v` is dropped, anything after `-` or `+`
/// is ignored and missing parts count as 0. Returns null when it is not a
/// number of up to three dot-separated parts.
List<int>? parseVersion(String? text) {
  if (text == null) return null;
  var core = text.trim();
  if (core.startsWith('v') || core.startsWith('V')) core = core.substring(1);
  final cut = core.indexOf(RegExp(r'[-+]'));
  if (cut >= 0) core = core.substring(0, cut);
  final parts = core.split('.');
  if (parts.length > 3) return null;
  final numbers = <int>[];
  for (final part in parts) {
    if (!_digits.hasMatch(part)) return null;
    numbers.add(int.parse(part));
  }
  while (numbers.length < 3) {
    numbers.add(0);
  }
  return numbers;
}

/// True when [candidate] is a higher version than [current]. Anything that
/// cannot be read counts as not newer.
bool isNewerVersion(String? candidate, String? current) {
  final a = parseVersion(candidate);
  final b = parseVersion(current);
  if (a == null || b == null) return false;
  for (var i = 0; i < 3; i++) {
    if (a[i] != b[i]) return a[i] > b[i];
  }
  return false;
}

/// Only HTTPS links on GitHub itself or its own download hosts
/// (`*.githubusercontent.com`) are ever opened.
bool isAllowedDownloadUrl(String? url) {
  final uri = url == null ? null : Uri.tryParse(url);
  if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) return false;
  if (uri.userInfo.isNotEmpty) return false;
  final host = uri.host.toLowerCase();
  return host == 'github.com' || host.endsWith('.githubusercontent.com');
}

/// A file attached to a release. [size] and [sha256] come from GitHub's
/// release asset data; [sha256] is lower-case hex without the `sha256:`
/// prefix. A `digest` that is present but not exactly `sha256:` plus 64
/// lower-case hex digits sets [sha256Invalid], and such an asset is never
/// installed in the app.
class ReleaseAsset {
  const ReleaseAsset({
    required this.name,
    required this.url,
    this.size,
    this.sha256,
    this.sha256Invalid = false,
  });

  final String name;
  final String url;
  final int? size;
  final String? sha256;
  final bool sha256Invalid;
}

final _digestPattern = RegExp(r'^sha256:([0-9a-f]{64})$');

/// The parts of a GitHub release the update notice uses. [notes] is untrusted
/// text from the release; show it as plain text only.
class ReleaseInfo {
  const ReleaseInfo({
    required this.version,
    required this.pageUrl,
    required this.notes,
    required this.assets,
  });

  /// The version without the leading `v`, e.g. `1.5.0`.
  final String version;
  final String pageUrl;
  final String notes;
  final List<ReleaseAsset> assets;

  /// Null when [json] is not a usable published release.
  static ReleaseInfo? tryParse(Object? json) {
    if (json is! Map) return null;
    if (json['draft'] == true || json['prerelease'] == true) return null;
    final tag = json['tag_name'];
    if (tag is! String) return null;
    final parsed = parseVersion(tag);
    if (parsed == null) return null;
    final assets = <ReleaseAsset>[];
    final rawAssets = json['assets'];
    if (rawAssets is List) {
      for (final asset in rawAssets) {
        if (asset is! Map) continue;
        final name = asset['name'];
        final url = asset['browser_download_url'];
        if (name is String && url is String) {
          final size = asset['size'];
          final digest = asset['digest'];
          final match = digest is String ? _digestPattern.firstMatch(digest) : null;
          assets.add(ReleaseAsset(
            name: name,
            url: url,
            size: size is int && size > 0 ? size : null,
            sha256: match?.group(1),
            sha256Invalid: digest != null && match == null,
          ));
        }
      }
    }
    final html = json['html_url'];
    return ReleaseInfo(
      version: parsed.join('.'),
      pageUrl: html is String && isAllowedDownloadUrl(html) ? html : releasesPageUrl,
      notes: _tidyNotes(json['body']),
      assets: assets,
    );
  }

  /// The link the Download button opens: the APK for the first of [abis] that
  /// the release has, otherwise the release page.
  String downloadUrl(List<String> abis) => assetFor(abis)?.url ?? pageUrl;

  /// The APK asset for the first of [abis] that the release has (and whose
  /// link passes [isAllowedDownloadUrl]), or null.
  ReleaseAsset? assetFor(List<String> abis) {
    for (final abi in abis) {
      final wanted = apkNameByAbi[abi];
      if (wanted == null) continue;
      for (final asset in assets) {
        if (asset.name == wanted && isAllowedDownloadUrl(asset.url)) {
          return asset;
        }
      }
    }
    return null;
  }
}

String _tidyNotes(Object? body) {
  if (body is! String) return '';
  var text = body
      .replaceAll('\r\n', '\n')
      .replaceAll(RegExp(r'[\u0000-\u0008\u000B\u000C\u000E-\u001F]'), '')
      .replaceAll(RegExp(r'\n{3,}'), '\n\n')
      .trim();
  if (text.length > maxReleaseNotesLength) {
    text = '${text.substring(0, maxReleaseNotesLength).trimRight()}…';
  }
  return text;
}

/// A newer release, with the link its Download button opens.
class UpdateOffer {
  const UpdateOffer({
    required this.release,
    required this.downloadUrl,
    this.apkAsset,
  });

  final ReleaseInfo release;
  final String downloadUrl;

  /// The APK the in-app Install button would download, or null when the
  /// release has none for this phone (only the Download button shows).
  final ReleaseAsset? apkAsset;
}

enum UpdateOutcome { available, upToDate, unreachable }

class UpdateResult {
  const UpdateResult(this.outcome, [this.offer]);

  final UpdateOutcome outcome;
  final UpdateOffer? offer;
}

/// Looks up the latest release and decides whether to tell the user. Keeps the
/// time of the last check and the skipped version in SharedPreferences.
class UpdateChecker {
  UpdateChecker({
    required Dio dio,
    required Future<String> Function() installedVersion,
    required Future<List<String>> Function() supportedAbis,
    DateTime Function() now = DateTime.now,
  })  : _dio = dio,
        _installedVersion = installedVersion,
        _supportedAbis = supportedAbis,
        _now = now;

  final Dio _dio;
  final Future<String> Function() _installedVersion;
  final Future<List<String>> Function() _supportedAbis;
  final DateTime Function() _now;

  /// The once-a-day check. Returns an offer only when a newer version exists
  /// that the user has not skipped. Never throws.
  Future<UpdateOffer?> checkIfDue() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final last = prefs.getInt(updateLastCheckKey);
      if (last != null) {
        final elapsed = _now().difference(DateTime.fromMillisecondsSinceEpoch(last));
        // A clock set back counts as due; otherwise the check would stall.
        if (!elapsed.isNegative && elapsed < updateCheckInterval) return null;
      }
      final result = await _check(prefs);
      final offer = result.offer;
      if (offer == null) return null;
      final skipped = prefs.getString(updateSkippedVersionKey);
      if (skipped != null && !isNewerVersion(offer.release.version, skipped)) {
        return null;
      }
      return offer;
    } catch (_) {
      return null;
    }
  }

  /// The "Check for updates" button: ignores the daily limit and the skipped
  /// version. Never throws.
  Future<UpdateResult> checkNow() async {
    try {
      return await _check(await SharedPreferences.getInstance());
    } catch (_) {
      return const UpdateResult(UpdateOutcome.unreachable);
    }
  }

  Future<UpdateResult> _check(SharedPreferences prefs) async {
    final Response<Object?> response;
    try {
      response = await _dio.get<Object?>(latestReleaseUrl);
    } on DioException {
      return const UpdateResult(UpdateOutcome.unreachable);
    }
    final release = ReleaseInfo.tryParse(response.data);
    if (release == null) return const UpdateResult(UpdateOutcome.unreachable);
    await prefs.setInt(updateLastCheckKey, _now().millisecondsSinceEpoch);
    if (!isNewerVersion(release.version, await _installedVersion())) {
      return const UpdateResult(UpdateOutcome.upToDate);
    }
    final abis = await _supportedAbis();
    return UpdateResult(
      UpdateOutcome.available,
      UpdateOffer(
        release: release,
        downloadUrl: release.downloadUrl(abis),
        apkAsset: release.assetFor(abis),
      ),
    );
  }

  /// Never show [version] again; a newer one still shows.
  Future<void> skipVersion(String version) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(updateSkippedVersionKey, version);
  }
}
