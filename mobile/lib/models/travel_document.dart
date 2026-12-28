import '../utils.dart';

/// A per-trip photo entry (e.g. "Day 1", "Day 2") — stored entirely on-device
/// (see [DocumentsRepository]) and never synced to the backend.
class TravelDocument {
  const TravelDocument({
    required this.id,
    required this.tripId,
    required this.title,
    this.notes = '',
    this.imagePaths = const [],
    this.expiryDate,
    this.reminderLeadDays,
  });

  final String id;
  final String tripId;
  final String title;
  final String notes;
  final List<String> imagePaths;

  /// The calendar day the document expires (UTC midnight, see
  /// [calendarDayOf]); null when the entry has no expiry.
  final DateTime? expiryDate;

  /// Days before [expiryDate] to remind; null means no reminder.
  final int? reminderLeadDays;

  /// True when the document has expired, or is inside its reminder window.
  bool expiryNeedsAttention(DateTime today) {
    final expiry = expiryDate;
    if (expiry == null) return false;
    final daysLeft = calendarDayOf(expiry).difference(calendarDayOf(today)).inDays;
    return daysLeft < 0 || (reminderLeadDays != null && daysLeft <= reminderLeadDays!);
  }

  TravelDocument copyWith({
    String? title,
    String? notes,
    List<String>? imagePaths,
    DateTime? expiryDate,
    int? reminderLeadDays,
    bool clearExpiry = false,
  }) {
    return TravelDocument(
      id: id,
      tripId: tripId,
      title: title ?? this.title,
      notes: notes ?? this.notes,
      imagePaths: imagePaths ?? this.imagePaths,
      expiryDate: clearExpiry ? null : expiryDate ?? this.expiryDate,
      reminderLeadDays: clearExpiry ? null : reminderLeadDays ?? this.reminderLeadDays,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'tripId': tripId,
        'title': title,
        'notes': notes,
        'imagePaths': imagePaths,
        // Only written when set, so entries without an expiry look as before.
        if (expiryDate != null) 'expiryDate': _dayText(expiryDate!),
        if (expiryDate != null && reminderLeadDays != null) 'reminderLeadDays': reminderLeadDays,
      };

  factory TravelDocument.fromJson(Map<String, dynamic> json) {
    // Entries saved before this became a multi-photo gallery had a single
    // nullable `imagePath` string instead of `imagePaths` — fold that into
    // a one-element list rather than losing the photo.
    final rawPaths = json['imagePaths'] as List<dynamic>?;
    final legacyPath = json['imagePath'] as String?;
    final imagePaths = rawPaths != null
        ? rawPaths.cast<String>()
        : (legacyPath != null ? [legacyPath] : const <String>[]);

    return TravelDocument(
      id: json['id'] as String,
      tripId: json['tripId'] as String,
      title: json['title'] as String,
      notes: json['notes'] as String? ?? '',
      imagePaths: imagePaths,
      expiryDate: _parseDay(json['expiryDate']),
      reminderLeadDays: (json['reminderLeadDays'] as num?)?.toInt(),
    );
  }
}

String _dayText(DateTime d) {
  final day = calendarDayOf(d);
  String two(int n) => n.toString().padLeft(2, '0');
  return '${day.year.toString().padLeft(4, '0')}-${two(day.month)}-${two(day.day)}';
}

DateTime? _parseDay(Object? raw) {
  if (raw is! String) return null;
  final parsed = DateTime.tryParse(raw);
  return parsed == null ? null : DateTime.utc(parsed.year, parsed.month, parsed.day);
}
