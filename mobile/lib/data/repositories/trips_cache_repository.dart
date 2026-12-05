import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../../models/trip.dart';

/// Keeps a copy of each account's trips on the phone, so the trips screens
/// open straight away and stay readable without a connection. The server is
/// still the source of truth: this is only the last list it sent.
///
/// The file is plain JSON in the app's private storage, not encrypted with
/// LocalVault. That was the owner's choice: other apps can't read app-private
/// storage, data_extraction_rules.xml keeps it out of cloud backup and
/// phone-to-phone transfer, and the privacy page describes it as "stored on
/// your phone". One file per account (`trips_cache/<userId>.json`), kept on
/// sign-out and deleted with the account.
class TripsCacheRepository {
  static const _folderName = 'trips_cache';
  static const _version = 1;
  static final _validUserId = RegExp(r'^[A-Za-z0-9_-]+$');

  /// Accounts deleted while this app is running. A refresh that was already
  /// in flight when the account was deleted must not write the file back.
  final _deleted = <String>{};

  /// The latest save started for each account. Saves for one account run
  /// one after another: they share one temp file, and two at once could mix
  /// their bytes or leave the older list as the saved copy.
  final _pending = <String, Future<void>>{};

  Future<File?> _file(String userId) async {
    // The id becomes a file name, so anything that could leave the folder
    // (a slash, "..") is refused.
    if (kIsWeb || !_validUserId.hasMatch(userId)) return null;
    final dir = await getApplicationDocumentsDirectory();
    return File('${dir.path}/$_folderName/$userId.json');
  }

  /// The saved trips for [userId], or null when there's no usable copy.
  /// A damaged file is deleted, so the app simply loads from the network.
  Future<({List<Trip> trips, DateTime savedAt})?> read(String userId) async {
    if (_deleted.contains(userId)) return null;
    final File? file;
    try {
      file = await _file(userId);
      if (file == null || !await file.exists()) return null;
    } catch (_) {
      return null;
    }
    try {
      final decoded = jsonDecode(await file.readAsString());
      // The id inside the file has to match too, so a file copied or
      // renamed to another account's name is never shown to that account.
      if (decoded is! Map ||
          decoded['v'] != _version ||
          decoded['userId'] != userId) {
        return null;
      }
      final trips = (decoded['trips'] as List)
          .map((json) => Trip.fromJson(json as Map<String, dynamic>))
          .toList();
      return (trips: trips, savedAt: DateTime.parse(decoded['savedAt'] as String));
    } catch (_) {
      try {
        await file.delete();
      } catch (_) {
        // Nothing more to do; the next successful load overwrites it.
      }
      return null;
    }
  }

  /// Saves [trips] as [userId]'s copy. Never throws: the copy is a
  /// convenience, and failing to save it must never fail a trips load.
  /// Callers don't wait for each other (a quick second edit, or an edit
  /// while a refresh saves), so each save waits for the one before it and
  /// the last one started is the copy that stays.
  Future<void> write(String userId, List<Trip> trips, {DateTime? now}) {
    final previous = _pending[userId] ?? Future<void>.value();
    final next = previous.then((_) => _write(userId, trips, now: now));
    _pending[userId] = next;
    return next.whenComplete(() {
      if (identical(_pending[userId], next)) _pending.remove(userId);
    });
  }

  Future<void> _write(String userId, List<Trip> trips, {DateTime? now}) async {
    if (_deleted.contains(userId)) return;
    try {
      final file = await _file(userId);
      if (file == null) return;
      await file.parent.create(recursive: true);
      final body = jsonEncode({
        'v': _version,
        'userId': userId,
        'savedAt': (now ?? DateTime.now()).toUtc().toIso8601String(),
        'trips': trips.map((trip) => trip.toJson()).toList(),
      });
      // Written next to it and then renamed, so a crash halfway through
      // leaves the old copy instead of half a file.
      final tmp = File('${file.path}.tmp');
      await tmp.writeAsString(body, flush: true);
      if (_deleted.contains(userId)) {
        await tmp.delete();
        return;
      }
      await tmp.rename(file.path);
    } catch (_) {
      // See above.
    }
  }

  /// Removes [userId]'s copy; used when the account is deleted.
  Future<void> deleteForUser({required String userId}) async {
    _deleted.add(userId);
    // A save already writing could otherwise rename its file back in after
    // the delete below. Saves never throw, so this only waits.
    await _pending[userId];
    final file = await _file(userId);
    if (file == null) return;
    for (final f in [file, File('${file.path}.tmp')]) {
      if (await f.exists()) await f.delete();
    }
  }
}
