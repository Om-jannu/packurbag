/// Blood groups the card accepts.
const bloodGroups = ['A+', 'A-', 'B+', 'B-', 'AB+', 'AB-', 'O+', 'O-', 'Unknown'];

const emergencyAllergiesMax = 500;
const emergencyNotesMax = 1000;
const emergencyCountryMax = 60;

String _clip(String value, int max) {
  final trimmed = value.trim();
  return trimmed.length > max ? trimmed.substring(0, max) : trimmed;
}

/// Medical details a helper may need. Kept on this phone only, encrypted (see
/// `EmergencyCardRepository`). Emergency contacts are not part of the card:
/// the SOS screen's contact list is the one source for them.
class EmergencyCard {
  EmergencyCard({
    String bloodGroup = 'Unknown',
    String allergies = '',
    String medicalNotes = '',
    String homeCountry = '',
    DateTime? updatedAt,
  })  : bloodGroup = bloodGroups.contains(bloodGroup) ? bloodGroup : 'Unknown',
        allergies = _clip(allergies, emergencyAllergiesMax),
        medicalNotes = _clip(medicalNotes, emergencyNotesMax),
        homeCountry = _clip(homeCountry, emergencyCountryMax),
        updatedAt = updatedAt ?? DateTime.now();

  final String bloodGroup;
  final String allergies;
  final String medicalNotes;
  final String homeCountry;
  final DateTime updatedAt;

  bool get isEmpty =>
      bloodGroup == 'Unknown' && allergies.isEmpty && medicalNotes.isEmpty && homeCountry.isEmpty;

  Map<String, dynamic> toJson() => {
        'bloodGroup': bloodGroup,
        'allergies': allergies,
        'medicalNotes': medicalNotes,
        'homeCountry': homeCountry,
        'updatedAt': updatedAt.toUtc().toIso8601String(),
      };

  /// Throws a [FormatException] when [json] is not a card.
  factory EmergencyCard.fromJson(Object? json) {
    if (json is! Map) throw const FormatException('Not an emergency card');
    String text(String key) {
      final value = json[key];
      return value is String ? value : '';
    }

    return EmergencyCard(
      bloodGroup: text('bloodGroup'),
      allergies: text('allergies'),
      medicalNotes: text('medicalNotes'),
      homeCountry: text('homeCountry'),
      updatedAt: DateTime.tryParse(text('updatedAt')),
    );
  }
}
