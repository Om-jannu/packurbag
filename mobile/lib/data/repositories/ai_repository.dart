import '../api_client.dart';
import '../app_exception.dart';

/// A single turn in an AI chat conversation, matching the chat-completion
/// `{role, content}` message shape the backend forwards verbatim to Groq.
class ChatMessage {
  static int _nextId = 0;

  /// Identifies this message across state updates (e.g. marking it failed,
  /// then retrying) — matching by [content] instead would break if the user
  /// ever sends the same text twice.
  final int id;
  final String role;
  final String content;
  final bool failed;

  ChatMessage({required this.role, required this.content, this.failed = false, int? id})
      : id = id ?? _nextId++;

  ChatMessage copyWith({bool? failed}) =>
      ChatMessage(id: id, role: role, content: content, failed: failed ?? this.failed);

  Map<String, dynamic> toJson() => {'role': role, 'content': content};

  Map<String, dynamic> toStorageJson() => {'id': id, 'role': role, 'content': content};

  factory ChatMessage.fromStorageJson(Map<String, dynamic> json) {
    final id = json['id'] as int;
    // Restoring bypasses the auto-increment above, so a fresh app process
    // (where _nextId starts back at 0) would otherwise hand out ids that
    // collide with ones already in the restored history — pull the counter
    // past every id we load.
    if (id >= _nextId) _nextId = id + 1;
    return ChatMessage(id: id, role: json['role'] as String, content: json['content'] as String);
  }
}

/// One activity the planner suggested.
class PlannedItem {
  const PlannedItem({required this.text, this.location = '', this.priority = 0});
  final String text;
  final String location;
  final int priority;
}

/// The planner's suggestions for one calendar day.
class PlannedDay {
  const PlannedDay({required this.date, required this.items});
  final DateTime date;
  final List<PlannedItem> items;
}

enum BookingKind { flight, hotel, train, cab, other }

/// An itinerary item read from a pasted booking, not saved yet.
class BookingDraft {
  const BookingDraft({
    required this.kind,
    required this.text,
    required this.date,
    this.location = '',
  });
  final BookingKind kind;
  final String text;
  final DateTime date;
  final String location;
}

class AiRepository {
  AiRepository(this._client);

  final ApiClient _client;

  /// Sends [message] plus prior [history] to the server-side Groq proxy,
  /// framed as a travel assistant. Passing [destination] (e.g. the active
  /// trip's destination) scopes the system prompt to that place; [tripContext]
  /// is an optional short summary (dates/budget/itinerary) for more
  /// personalized answers when a trip is selected.
  /// The API key never lives in the client — see server/src/routes/ai.routes.ts.
  Future<String> sendChatMessage({
    required String message,
    List<ChatMessage> history = const [],
    String? destination,
    String? tripContext,
  }) async {
    final response = await _client.post('/ai/chat', data: {
      'message': message,
      'history': history.map((m) => m.toJson()).toList(),
      'destination': ?destination,
      'tripContext': ?tripContext,
      // Groq can take several seconds even when the server is awake, which
      // would wrongly show the "waking up the server" banner.
    }, mayBeSlow: true);

    if (response['success'] != true) {
      throw AppException(
          response['message'] as String? ?? 'AI chat request failed');
    }
    return response['message'] as String? ?? '';
  }

  /// Asks the server to draft a day-by-day plan. Dates go out as plain
  /// `yyyy-MM-dd` days. Nothing is saved; the caller shows the drafts first.
  Future<List<PlannedDay>> planTrip({
    required String destination,
    required DateTime startDate,
    required DateTime endDate,
    double? budget,
    String? budgetCurrency,
    List<String> interests = const [],
  }) async {
    final response = await _client.post('/ai/plan-trip', data: {
      'destination': destination,
      'startDate': _day(startDate),
      'endDate': _day(endDate),
      'budget': ?budget,
      'budgetCurrency': ?budgetCurrency,
      if (interests.isNotEmpty) 'interests': interests,
    }, mayBeSlow: true);
    if (response['success'] != true) {
      throw AppException(response['message'] as String? ?? "Couldn't draft a plan, try again");
    }
    final days = (response['data'] as Map?)?['days'];
    if (days is! List) throw const AppException("Couldn't draft a plan, try again");
    return [
      for (final day in days.whereType<Map>())
        if (_parseDay(day['date']) case final date?)
          PlannedDay(date: date, items: [
            for (final item in (day['items'] as List? ?? const []).whereType<Map>())
              if (item['text'] is String && (item['text'] as String).isNotEmpty)
                PlannedItem(
                  text: item['text'] as String,
                  location: item['location'] as String? ?? '',
                  priority: (item['priority'] as num?)?.toInt().clamp(0, 4) ?? 0,
                ),
          ]),
    ].where((d) => d.items.isNotEmpty).toList();
  }

  /// Sends pasted booking text to the server to be read into drafts. The
  /// server does not keep the text. Nothing is saved here.
  Future<List<BookingDraft>> parseBooking(String text) async {
    final response = await _client.post('/ai/parse-booking', data: {'text': text}, mayBeSlow: true);
    if (response['success'] != true) {
      throw AppException(response['message'] as String? ?? "Couldn't read that booking, try again");
    }
    final items = (response['data'] as Map?)?['items'];
    if (items is! List) throw const AppException("Couldn't read that booking, try again");
    return [
      for (final item in items.whereType<Map>())
        if (item['text'] is String && _parseDay(item['date']) != null)
          BookingDraft(
            kind: BookingKind.values.asNameMap()[item['kind']] ?? BookingKind.other,
            text: item['text'] as String,
            date: _parseDay(item['date'])!,
            location: item['location'] as String? ?? '',
          ),
    ];
  }

  static String _day(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  static DateTime? _parseDay(Object? value) {
    if (value is! String) return null;
    final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(value);
    if (match == null) return null;
    return DateTime.utc(int.parse(match[1]!), int.parse(match[2]!), int.parse(match[3]!));
  }
}
