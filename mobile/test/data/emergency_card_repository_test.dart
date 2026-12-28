import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:packurbag/data/local_vault.dart';
import 'package:packurbag/data/repositories/emergency_card_repository.dart';
import 'package:packurbag/models/emergency_card.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../helpers/fake_api.dart';

void main() {
  late EmergencyCardRepository repo;

  setUp(() {
    setUpStorage();
    LocalVault.resetForTest();
    repo = EmergencyCardRepository(LocalVault());
  });

  final card = EmergencyCard(
    bloodGroup: 'O-',
    allergies: 'Penicillin, peanuts',
    medicalNotes: 'Asthma inhaler in the bag',
    homeCountry: 'India',
  );

  test('nothing saved reads as no card', () async {
    expect(await repo.load('u1'), isNull);
    expect(await repo.hasStoredData('u1'), isFalse);
  });

  test('round trip', () async {
    await repo.save('u1', card);
    final loaded = (await repo.load('u1'))!;
    expect(loaded.bloodGroup, 'O-');
    expect(loaded.allergies, 'Penicillin, peanuts');
    expect(loaded.medicalNotes, 'Asthma inhaler in the bag');
    expect(loaded.homeCountry, 'India');
  });

  test('it is encrypted at rest', () async {
    await repo.save('u1', card);
    final raw = (await SharedPreferences.getInstance()).getString(emergencyCardKey('u1'))!;
    expect(raw.startsWith('enc1:'), isTrue);
    for (final secret in ['Penicillin', 'peanuts', 'Asthma', 'India', 'O-']) {
      expect(raw.contains(secret), isFalse);
    }
  });

  test('cards of different accounts are separate and delete removes only one', () async {
    await repo.save('u1', card);
    await repo.save('u2', EmergencyCard(bloodGroup: 'A+'));
    await repo.delete('u1');
    expect(await repo.load('u1'), isNull);
    expect((await repo.load('u2'))!.bloodGroup, 'A+');
  });

  test('damaged data reads as null but is reported as stored', () async {
    await repo.save('u1', card);
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(emergencyCardKey('u1'))!;
    await prefs.setString(emergencyCardKey('u1'), '${raw.substring(0, raw.length - 6)}AAAAAA');
    expect(await repo.load('u1'), isNull);
    expect(await repo.hasStoredData('u1'), isTrue);
    await prefs.setString(emergencyCardKey('u1'), 'plain text');
    expect(await repo.load('u1'), isNull);
  });

  test('data sealed with another key reads as null', () async {
    await repo.save('u1', card);
    FlutterSecureStorage.setMockInitialValues({});
    LocalVault.resetForTest();
    expect(await EmergencyCardRepository(LocalVault()).load('u1'), isNull);
  });

  test('model limits and blood group', () {
    final big = EmergencyCard(
      bloodGroup: 'Z+',
      allergies: 'a' * 900,
      medicalNotes: 'n' * 2000,
      homeCountry: 'c' * 200,
    );
    expect(big.bloodGroup, 'Unknown');
    expect(big.allergies.length, emergencyAllergiesMax);
    expect(big.medicalNotes.length, emergencyNotesMax);
    expect(big.homeCountry.length, emergencyCountryMax);
    expect(EmergencyCard().isEmpty, isTrue);
    expect(() => EmergencyCard.fromJson('nope'), throwsFormatException);
  });
}
