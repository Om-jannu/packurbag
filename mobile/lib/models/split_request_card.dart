/// The payload of a split request card in chat. It comes from the server but
/// is still checked field by field, like [SharedItinerary.tryParse]: it is
/// only ever displayed, never executed. Anything unexpected gives null and
/// the chat shows the message text instead (which is also what apps without
/// request cards show).
class SplitRequestCard {
  const SplitRequestCard({
    required this.requestId,
    required this.amountMinor,
    required this.currency,
    this.note = '',
    this.tripTitle = '',
  });

  final String requestId;
  final int amountMinor;
  final String currency;
  final String note;
  final String tripTitle;

  static const version = 1;
  static const maxAmountMinor = 100000000;

  double get amount => amountMinor / 100;

  static SplitRequestCard? tryParse(Object? payload) {
    if (payload is! Map) return null;
    if (payload['v'] != version) return null;
    final id = payload['requestId'];
    if (id is! String || !RegExp(r'^[0-9a-fA-F]{24}$').hasMatch(id)) return null;
    final amount = payload['amountMinor'];
    if (amount is! int || amount < 1 || amount > maxAmountMinor) return null;
    final currency = payload['currency'];
    if (currency is! String || !RegExp(r'^[A-Z]{3}$').hasMatch(currency)) return null;
    final note = _text(payload['note'], 100);
    final tripTitle = _text(payload['tripTitle'], 80);
    if (note == null || tripTitle == null) return null;
    return SplitRequestCard(
      requestId: id,
      amountMinor: amount,
      currency: currency,
      note: note,
      tripTitle: tripTitle,
    );
  }

  /// Missing is fine (empty); present must be text within [max].
  static String? _text(Object? value, int max) {
    if (value == null) return '';
    if (value is! String) return null;
    final trimmed = value.trim();
    return trimmed.length > max ? null : trimmed;
  }
}
