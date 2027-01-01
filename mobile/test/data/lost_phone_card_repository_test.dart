import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:packurbag/data/local_vault.dart';
import 'package:packurbag/data/repositories/lost_phone_card_repository.dart';
import 'package:packurbag/models/lost_phone_card.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/fake_api.dart';

void main() {
  late LostPhoneCardRepository repo;

  setUp(() {
    setUpStorage();
    LocalVault.resetForTest();
    repo = LostPhoneCardRepository(LocalVault());
  });

  final card = LostPhoneCard(
    ownerName: 'Asha Rao',
    phone: '+91 98765 43210',
    email: 'asha@example.com',
    rewardNote: 'Dinner on me',
  );

  test('nothing saved reads as no card', () async {
    expect(await repo.load('u1'), isNull);
    expect(await repo.hasStoredData('u1'), isFalse);
  });

  test('round trip', () async {
    await repo.save('u1', card);
    final loaded = (await repo.load('u1'))!;
    expect(loaded.ownerName, 'Asha Rao');
    expect(loaded.phone, '+91 98765 43210');
    expect(loaded.email, 'asha@example.com');
    expect(loaded.rewardNote, 'Dinner on me');
  });

  test('it is encrypted at rest', () async {
    await repo.save('u1', card);
    final raw = (await SharedPreferences.getInstance()).getString(lostPhoneCardKey('u1'))!;
    expect(raw.startsWith('enc1:'), isTrue);
    for (final secret in ['Asha', '98765', 'example.com', 'Dinner']) {
      expect(raw.contains(secret), isFalse, reason: secret);
    }
  });

  test('cards of different accounts are separate and delete removes only one', () async {
    await repo.save('u1', card);
    await repo.save('u2', LostPhoneCard(ownerName: 'Ravi', phone: '9876543210'));
    await repo.delete('u1');
    expect(await repo.load('u1'), isNull);
    expect(await repo.hasStoredData('u1'), isFalse);
    expect((await repo.load('u2'))!.ownerName, 'Ravi');
  });

  test('damaged data reads as null but is reported as stored', () async {
    await repo.save('u1', card);
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(lostPhoneCardKey('u1'))!;
    await prefs.setString(lostPhoneCardKey('u1'), '${raw.substring(0, raw.length - 6)}AAAAAA');
    expect(await repo.load('u1'), isNull);
    expect(await repo.hasStoredData('u1'), isTrue);
    await prefs.setString(lostPhoneCardKey('u1'), 'plain text');
    expect(await repo.load('u1'), isNull);
  });

  test('data sealed with another key reads as null', () async {
    await repo.save('u1', card);
    FlutterSecureStorage.setMockInitialValues({});
    LocalVault.resetForTest();
    expect(await LostPhoneCardRepository(LocalVault()).load('u1'), isNull);
  });

  group('model', () {
    test('limits', () {
      final big = LostPhoneCard(
        ownerName: 'n' * 200,
        phone: '1' * 100,
        email: 'e' * 300,
        rewardNote: 'r' * 500,
      );
      expect(big.ownerName.length, lostPhoneNameMax);
      expect(big.phone.length, lostPhonePhoneMax);
      expect(big.email.length, lostPhoneEmailMax);
      expect(big.rewardNote.length, lostPhoneRewardMax);
      expect(() => LostPhoneCard.fromJson('nope'), throwsFormatException);
    });

    test('phone needs 7 to 15 digits', () {
      expect(isValidLostPhoneNumber('+91 98765 43210'), isTrue);
      expect(isValidLostPhoneNumber('(022) 2345-6789'), isTrue);
      expect(isValidLostPhoneNumber('1234567'), isTrue);
      expect(isValidLostPhoneNumber('123456'), isFalse);
      expect(isValidLostPhoneNumber('1234567890123456'), isFalse);
      expect(isValidLostPhoneNumber('98765abc43210'), isFalse);
      expect(isValidLostPhoneNumber(''), isFalse);
    });

    test('email needs an @ and a dot after it', () {
      expect(isValidLostPhoneEmail('a@b.co'), isTrue);
      expect(isValidLostPhoneEmail('asha.rao@mail.example.com'), isTrue);
      expect(isValidLostPhoneEmail('asha@example'), isFalse);
      expect(isValidLostPhoneEmail('@example.com'), isFalse);
      expect(isValidLostPhoneEmail('asha@.com'), isFalse);
      expect(isValidLostPhoneEmail('asha@example.'), isFalse);
      expect(isValidLostPhoneEmail('a b@example.com'), isFalse);
      expect(isValidLostPhoneEmail('a@@b.com'), isFalse);
    });

    test('a card needs a name and at least one contact, and every filled field must be valid', () {
      expect(LostPhoneCard(phone: '9876543210').isValid, isFalse);
      expect(LostPhoneCard(ownerName: 'A').isValid, isFalse);
      expect(LostPhoneCard(ownerName: 'A', phone: '9876543210').isValid, isTrue);
      expect(LostPhoneCard(ownerName: 'A', email: 'a@b.co').isValid, isTrue);
      expect(LostPhoneCard(ownerName: 'A', phone: '12', email: 'a@b.co').isValid, isFalse);
      expect(LostPhoneCard(ownerName: 'A', phone: '9876543210', email: 'bad').isValid, isFalse);
    });

    test('the finder text', () {
      expect(
        card.finderText,
        'If found, please contact Asha Rao at +91 98765 43210 / asha@example.com. Reward: Dinner on me',
      );
      expect(
        LostPhoneCard(ownerName: 'Ravi', email: 'r@x.io').finderText,
        'If found, please contact Ravi at r@x.io.',
      );
    });
  });
}
