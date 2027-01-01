import 'package:flutter_test/flutter_test.dart';
import 'package:packurbag/data/split_models.dart';
import 'package:packurbag/models/trip.dart';
import 'package:packurbag/models/user.dart';
import 'package:packurbag/utils/share_name.dart';
import 'package:packurbag/utils/split_share.dart';
import 'package:packurbag/utils/split_settlement.dart';

final _trip = Trip(
  id: 't',
  title: 'Goa',
  destination: 'Goa',
  startDate: DateTime.utc(2030, 1, 1),
  endDate: DateTime.utc(2030, 1, 5),
);

User _user(String username, {String email = 'a@b.c', String id = 'u1'}) =>
    User(id: id, username: username, userEmail: email);

void main() {
  group('shareNameFor', () {
    test('uses the account username shown in Profile', () {
      expect(shareNameFor(_user('Asha')), 'Asha');
      expect(shareNameFor(_user('  Asha  ')), 'Asha');
    });

    test('is Me when nobody is signed in or the name is empty', () {
      expect(shareNameFor(null), 'Me');
      expect(shareNameFor(_user('')), 'Me');
      expect(shareNameFor(_user('   ')), 'Me');
    });

    test('never shows an email or a raw account id', () {
      expect(shareNameFor(_user('asha@example.com')), 'Me');
      expect(shareNameFor(_user('65f1c2a9b7d4e8a012345678')), 'Me');
      expect(shareNameFor(_user('9876543210')), 'Me');
      // A short number or a normal word is a legitimate name.
      expect(shareNameFor(_user('Asha99')), 'Asha99');
    });

    test('a very long name is cut', () {
      expect(shareNameFor(_user('x' * 100)).length, 40);
    });
  });

  group('texts for other people', () {
    const asha = SplitPerson(id: 'a', name: 'Asha');
    const you = SplitPerson.you;
    const line = Transfer(from: asha, to: you, amount: 1250);

    test('without a name the user is Me, never You', () {
      expect(transferShareLine(line, 'INR'), 'Asha pays Me INR 1,250');
    });

    test('with the account name the user is that name', () {
      expect(transferShareLine(line, 'INR', youName: shareNameFor(_user('Om'))), 'Asha pays Om INR 1,250');
    });

    test('the fallback name is not sent as the UPI payee name', () {
      final trip = _trip;
      final link = upiLinkForTransfer(line, 'INR', trip: trip, upiId: 'me@bank', youName: shareFallbackName)!;
      expect(link, isNot(contains('pn=')));
      final named = upiLinkForTransfer(line, 'INR', trip: trip, upiId: 'me@bank', youName: 'Om')!;
      expect(named, contains('pn=Om'));
    });
  });
}
