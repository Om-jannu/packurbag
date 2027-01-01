const lostPhoneNameMax = 60;
const lostPhonePhoneMax = 30;
const lostPhoneEmailMax = 100;
const lostPhoneRewardMax = 120;

String _clip(String value, int max) {
  final trimmed = value.trim();
  return trimmed.length > max ? trimmed.substring(0, max) : trimmed;
}

/// A phone number is 7 to 15 digits; spaces, dashes, brackets and a leading
/// plus are allowed around them.
bool isValidLostPhoneNumber(String value) {
  final text = value.trim();
  if (!RegExp(r'^\+?[0-9 ()\-]+$').hasMatch(text)) return false;
  final digits = text.replaceAll(RegExp(r'[^0-9]'), '').length;
  return digits >= 7 && digits <= 15;
}

/// An email needs something before an `@` and a dot after it, with no
/// spaces. It is not a full address check: it only catches typos.
bool isValidLostPhoneEmail(String value) {
  final text = value.trim();
  if (text.contains(RegExp(r'\s'))) return false;
  final at = text.indexOf('@');
  if (at < 1 || at != text.lastIndexOf('@')) return false;
  final domain = text.substring(at + 1);
  final dot = domain.lastIndexOf('.');
  return dot > 0 && dot < domain.length - 1;
}

/// The details a person who finds the phone would need to reach the owner.
/// Kept on this phone only, encrypted (see `LostPhoneCardRepository`).
class LostPhoneCard {
  LostPhoneCard({
    String ownerName = '',
    String phone = '',
    String email = '',
    String rewardNote = '',
    DateTime? updatedAt,
  })  : ownerName = _clip(ownerName, lostPhoneNameMax),
        phone = _clip(phone, lostPhonePhoneMax),
        email = _clip(email, lostPhoneEmailMax),
        rewardNote = _clip(rewardNote, lostPhoneRewardMax),
        updatedAt = updatedAt ?? DateTime.now();

  final String ownerName;
  final String phone;
  final String email;
  final String rewardNote;
  final DateTime updatedAt;

  /// Name required, at least one valid way to reach the owner, and any field
  /// that is filled in must be valid.
  bool get isValid => nameError == null && contactError == null && phoneError == null && emailError == null;

  String? get nameError => ownerName.isEmpty ? 'Enter your name' : null;

  String? get phoneError => phone.isNotEmpty && !isValidLostPhoneNumber(phone)
      ? 'A phone number has 7 to 15 digits'
      : null;

  String? get emailError =>
      email.isNotEmpty && !isValidLostPhoneEmail(email) ? 'Enter a valid email address' : null;

  String? get contactError => phone.isEmpty && email.isEmpty ? 'Add a phone number or an email' : null;

  /// The text for the lock-screen message, e.g.
  /// "If found, please contact Asha at +91 98765 43210 / asha@example.com. Reward: dinner on me."
  String get finderText {
    final contacts = [if (phone.isNotEmpty) phone, if (email.isNotEmpty) email].join(' / ');
    final base = 'If found, please contact $ownerName at $contacts.';
    return rewardNote.isEmpty ? base : '$base Reward: $rewardNote';
  }

  Map<String, dynamic> toJson() => {
        'ownerName': ownerName,
        'phone': phone,
        'email': email,
        'rewardNote': rewardNote,
        'updatedAt': updatedAt.toUtc().toIso8601String(),
      };

  /// Throws a [FormatException] when [json] is not a card.
  factory LostPhoneCard.fromJson(Object? json) {
    if (json is! Map) throw const FormatException('Not a lost-phone card');
    String text(String key) {
      final value = json[key];
      return value is String ? value : '';
    }

    return LostPhoneCard(
      ownerName: text('ownerName'),
      phone: text('phone'),
      email: text('email'),
      rewardNote: text('rewardNote'),
      updatedAt: DateTime.tryParse(text('updatedAt')),
    );
  }
}
