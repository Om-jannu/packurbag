import 'package:flutter_test/flutter_test.dart';
import 'package:packurbag/data/api_client.dart';
import 'package:packurbag/data/app_exception.dart';
import 'package:packurbag/data/repositories/account_repository.dart';
import 'package:packurbag/data/repositories/auth_repository.dart';
import 'package:packurbag/data/repositories/currency_repository.dart';
import 'package:packurbag/data/repositories/discovery_repository.dart';
import 'package:packurbag/data/repositories/expense_repository.dart';
import 'package:packurbag/data/repositories/itinerary_repository.dart';
import 'package:packurbag/data/repositories/message_repository.dart';
import 'package:packurbag/data/repositories/packing_repository.dart';
import 'package:packurbag/data/repositories/trip_repository.dart';
import 'package:packurbag/data/repositories/weather_repository.dart';
import 'package:packurbag/data/token_storage.dart';
import 'package:packurbag/models/expense.dart';

import '../helpers/fake_api.dart';

Matcher throwsAppException(String message) =>
    throwsA(isA<AppException>().having((e) => e.message, 'message', message));

void main() {
  late FakeAdapter adapter;
  late ApiClient client;

  setUp(() {
    setUpStorage(secure: storedTokens());
    adapter = FakeAdapter((o) async => json(200, {'success': true}));
    client = ApiClient.forTesting(adapter: adapter);
  });

  void answer(int status, Object body) => adapter.handler = (o) async => json(status, body);

  FakeRequest last() => adapter.requests.last;

  final start = DateTime.utc(2026, 3, 1);
  final end = DateTime.utc(2026, 3, 5);

  group('TripRepository', () {
    late TripRepository repo;
    setUp(() => repo = TripRepository(client));

    test('fetchTrips parses trips with their nested items', () async {
      answer(200, {
        'success': true,
        'data': [
          {
            '_id': 't1',
            'title': 'Goa',
            'destination': 'Goa, India',
            'startDate': start.toIso8601String(),
            'endDate': end.toIso8601String(),
            'budgetAmount': 20000,
            'itinerary': [
              {'_id': 'i1', 'text': 'Beach', 'date': start.toIso8601String(), 'priority': 2},
            ],
            'packingItems': [
              {'_id': 'p1', 'text': 'Sunscreen', 'packed': true},
            ],
            'expenses': [
              {'_id': 'e1', 'title': 'Taxi', 'amount': 450, 'date': start.toIso8601String()},
            ],
          },
        ],
      });

      final trips = await repo.fetchTrips('u1');

      expect(last().method, 'GET');
      expect(last().path, '/trips');
      final trip = trips.single;
      expect(trip.id, 't1');
      expect(trip.coverColor, 'FF6B4A');
      expect(trip.budgetAmount, 20000);
      expect(trip.itinerary.single.priority, 2);
      expect(trip.packingItems.single.packed, isTrue);
      expect(trip.packingItems.single.category, 'General');
      expect(trip.expenses.single.amount, 450.0);
      expect(trip.expenses.single.currency, 'INR');
    });

    test('addTrip returns the new trip id, or null when the server sends none', () async {
      answer(201, {'success': true, 'data': {'_id': 't9'}});
      expect(
        await repo.addTrip(userId: 'u1', title: 'a', destination: 'b', startDate: start, endDate: end),
        't9',
      );
      answer(201, {'success': true, 'message': 'Trip added successfully'});
      expect(
        await repo.addTrip(userId: 'u1', title: 'a', destination: 'b', startDate: start, endDate: end),
        isNull,
      );
    });
    test('addTrip posts the trip', () async {
      await repo.addTrip(
        userId: 'u1',
        title: 'Goa',
        destination: 'Goa, India',
        startDate: start,
        endDate: end,
        budgetAmount: 100,
      );
      expect(last().method, 'POST');
      expect(last().path, '/trips');
      expect(last().data, {
        'title': 'Goa',
        'destination': 'Goa, India',
        'startDate': start.toIso8601String(),
        'endDate': end.toIso8601String(),
        'coverColor': 'FF6B4A',
        'budgetAmount': 100.0,
        'budgetCurrency': 'INR',
      });
    });

    test('updateTrip and deleteTrip use the trip path', () async {
      await repo.updateTrip(
        userId: 'u1',
        tripId: 't1',
        title: 'Goa',
        destination: 'Goa',
        startDate: start,
        endDate: end,
      );
      expect((last().method, last().path), ('PUT', '/trips/t1'));
      await repo.deleteTrip(userId: 'u1', tripId: 't1');
      expect((last().method, last().path), ('DELETE', '/trips/t1'));
    });

    test('success:false and 4xx bodies become AppException(message)', () async {
      answer(200, {'success': false, 'message': 'You can have up to 100 trips'});
      await expectLater(
        repo.addTrip(userId: 'u1', title: 'a', destination: 'b', startDate: start, endDate: end),
        throwsAppException('You can have up to 100 trips'),
      );
      answer(404, {'success': false, 'message': 'Trip not found'});
      await expectLater(
        repo.deleteTrip(userId: 'u1', tripId: 'x'),
        throwsAppException('Trip not found'),
      );
    });
  });

  group('ItineraryRepository', () {
    late ItineraryRepository repo;
    setUp(() => repo = ItineraryRepository(client));

    test('addItems posts arrays of at most 50 and stops at the first failure', () async {
      final items = [
        for (var i = 0; i < 120; i++)
          (text: 'stop $i', date: start, priority: 1, location: i == 0 ? 'Fort' : ''),
      ];
      await repo.addItems(userId: 'u1', tripId: 't1', items: items);
      final posts = adapter.to('/trips/t1/itinerary');
      expect(posts.map((r) => (r.data as List).length), [50, 50, 20]);
      expect((posts.first.data as List).first, {
        'text': 'stop 0',
        'date': start.toIso8601String(),
        'priority': 1,
        'location': 'Fort',
      });

      adapter.requests.clear();
      answer(400, {'success': false, 'message': 'A trip can have up to 200 activities'});
      await expectLater(
        repo.addItems(userId: 'u1', tripId: 't1', items: items),
        throwsAppException('A trip can have up to 200 activities'),
      );
      expect(adapter.to('/trips/t1/itinerary'), hasLength(1));
    });
    test('addItem, updateItem, deleteItem and setCompleted', () async {
      await repo.addItem(userId: 'u1', tripId: 't1', text: 'Beach', date: start, priority: 1);
      expect((last().method, last().path), ('POST', '/trips/t1/itinerary'));
      expect(last().data, {
        'text': 'Beach',
        'date': start.toIso8601String(),
        'priority': 1,
        'location': '',
      });

      await repo.updateItem(
        userId: 'u1',
        tripId: 't1',
        itemId: 'i1',
        text: 'Fort',
        date: end,
        priority: 0,
        location: 'Aguada',
      );
      expect((last().method, last().path), ('PUT', '/trips/t1/itinerary/i1'));
      expect((last().data as Map)['location'], 'Aguada');

      await repo.deleteItem(userId: 'u1', tripId: 't1', itemId: 'i1');
      expect((last().method, last().path), ('DELETE', '/trips/t1/itinerary/i1'));

      await repo.setCompleted(userId: 'u1', tripId: 't1', itemId: 'i1', completed: true);
      expect((last().method, last().path), ('PUT', '/trips/t1/itinerary/i1/completedStatus'));
      expect(last().data, {'completed': true});
    });

    test('errors carry the backend message', () async {
      answer(400, {'success': false, 'message': 'A trip can have up to 200 activities'});
      await expectLater(
        repo.addItem(userId: 'u1', tripId: 't1', text: 'x', date: start),
        throwsAppException('A trip can have up to 200 activities'),
      );
      answer(200, {'success': false, 'message': 'Itinerary item not found'});
      await expectLater(
        repo.deleteItem(userId: 'u1', tripId: 't1', itemId: 'x'),
        throwsAppException('Itinerary item not found'),
      );
    });
  });

  group('PackingRepository', () {
    late PackingRepository repo;
    setUp(() => repo = PackingRepository(client));

    test('addItem and addItems post to the packing path', () async {
      await repo.addItem(userId: 'u1', tripId: 't1', text: 'Socks');
      expect((last().method, last().path), ('POST', '/trips/t1/packing'));
      expect(last().data, {'text': 'Socks', 'category': 'General'});

      await repo.addItems(userId: 'u1', tripId: 't1', items: [('Socks', 'Clothes'), ('Charger', 'Tech')]);
      expect(last().data, [
        {'text': 'Socks', 'category': 'Clothes'},
        {'text': 'Charger', 'category': 'Tech'},
      ]);
    });

    test('updateItem, deleteItem and setPacked', () async {
      await repo.updateItem(userId: 'u1', tripId: 't1', itemId: 'p1', text: 'Hat', category: 'Clothes');
      expect((last().method, last().path), ('PUT', '/trips/t1/packing/p1'));
      expect(last().data, {'text': 'Hat', 'category': 'Clothes'});

      await repo.deleteItem(userId: 'u1', tripId: 't1', itemId: 'p1');
      expect((last().method, last().path), ('DELETE', '/trips/t1/packing/p1'));

      await repo.setPacked(userId: 'u1', tripId: 't1', itemId: 'p1', packed: false);
      expect((last().method, last().path), ('PUT', '/trips/t1/packing/p1/packedStatus'));
      expect(last().data, {'packed': false});
    });

    test('errors carry the backend message', () async {
      answer(400, {'success': false, 'message': 'Add at most 100 items at once'});
      await expectLater(
        repo.addItems(userId: 'u1', tripId: 't1', items: [('a', 'b')]),
        throwsAppException('Add at most 100 items at once'),
      );
      answer(200, {'success': false, 'message': 'Packing item not found'});
      await expectLater(
        repo.setPacked(userId: 'u1', tripId: 't1', itemId: 'x', packed: true),
        throwsAppException('Packing item not found'),
      );
    });
  });

  group('ExpenseRepository', () {
    late ExpenseRepository repo;
    setUp(() => repo = ExpenseRepository(client));

    test('addExpense posts the expense and returns the created one', () async {
      answer(201, {
        'success': true,
        'message': 'Expense added',
        'data': {'_id': 'e1', 'title': 'Taxi', 'amount': 450, 'currency': 'INR', 'category': 'Transport', 'date': start.toIso8601String()},
      });

      final expense = await repo.addExpense(
        userId: 'u1',
        tripId: 't1',
        title: 'Taxi',
        amount: 450,
        category: 'Transport',
        date: start,
      );

      expect((last().method, last().path), ('POST', '/trips/t1/expenses'));
      expect(last().data, {
        'title': 'Taxi',
        'amount': 450.0,
        'currency': 'INR',
        'category': 'Transport',
        'date': start.toIso8601String(),
      });
      expect(expense.id, 'e1');
      expect(expense.amount, 450.0);
      expect(expense.date, start);
    });

    test('updateExpense and deleteExpense use the expense path', () async {
      await repo.updateExpense(userId: 'u1', tripId: 't1', expenseId: 'e1', title: 'Bus', amount: 50);
      expect((last().method, last().path), ('PUT', '/trips/t1/expenses/e1'));
      expect(last().data, {'title': 'Bus', 'amount': 50.0, 'currency': 'INR', 'category': 'Other'});

      await repo.deleteExpense(userId: 'u1', tripId: 't1', expenseId: 'e1');
      expect((last().method, last().path), ('DELETE', '/trips/t1/expenses/e1'));
    });

    test('errors carry the backend message', () async {
      answer(400, {'success': false, 'message': 'Enter a valid amount'});
      await expectLater(
        repo.addExpense(userId: 'u1', tripId: 't1', title: 'x', amount: -1),
        throwsAppException('Enter a valid amount'),
      );
      answer(200, {'success': false, 'message': 'Expense not found'});
      await expectLater(
        repo.deleteExpense(userId: 'u1', tripId: 't1', expenseId: 'x'),
        throwsAppException('Expense not found'),
      );
    });
  });

  test('dates are sent as calendar dates in UTC', () async {
    // Local 20:00 is past midnight UTC in Asia and before it in America;
    // either way the day the user picked must be the day that's sent.
    final evening = DateTime(2026, 12, 1, 20);
    await ItineraryRepository(client)
        .addItem(userId: 'u1', tripId: 't1', text: 'Dinner', date: evening);
    expect((last().data as Map)['date'], '2026-12-01T00:00:00.000Z');
    await TripRepository(client).addTrip(
      userId: 'u1',
      title: 'Goa',
      destination: 'Goa',
      startDate: evening,
      endDate: evening,
    );
    expect((last().data as Map)['startDate'], '2026-12-01T00:00:00.000Z');
    expect((last().data as Map)['endDate'], '2026-12-01T00:00:00.000Z');
    // Expenses keep their wall-clock time so same-day expenses stay in order.
    answer(201, {
      'success': true,
      'data': {'_id': 'e1', 'title': 'Taxi', 'amount': 450, 'date': '2026-12-01T20:15:00.000Z'},
    });
    await ExpenseRepository(client).addExpense(
      userId: 'u1',
      tripId: 't1',
      title: 'Taxi',
      amount: 450,
      date: DateTime(2026, 12, 1, 20, 15),
    );
    expect((last().data as Map)['date'], '2026-12-01T20:15:00.000Z');
  });
  group('AuthRepository', () {
    late AuthRepository repo;
    setUp(() => repo = AuthRepository(client));

    test('login saves the tokens and returns the user', () async {
      answer(200, {
        'success': true,
        'data': {'_id': 'u1', 'username': 'asha', 'userEmail': 'asha@example.com', 'isDiscoverable': true},
        'accessToken': 'access-1',
        'refreshToken': 'refresh-1',
      });

      final user = await repo.login(userEmail: 'asha@example.com', password: 'password123');

      expect((last().method, last().path), ('POST', '/login'));
      expect(last().data, {'userEmail': 'asha@example.com', 'password': 'password123'});
      expect(user.id, 'u1');
      expect(user.isDiscoverable, isTrue);
      expect(await TokenStorage.instance.accessToken, 'access-1');
      expect(await TokenStorage.instance.refreshToken, 'refresh-1');
    });

    test('register surfaces the backend error message', () async {
      answer(400, {'success': false, 'message': 'An account with this email already exists'});
      await expectLater(
        repo.register(username: 'asha', userEmail: 'asha@example.com', password: 'password123'),
        throwsAppException('An account with this email already exists'),
      );
      expect((last().method, last().path), ('POST', '/register'));
    });
  });

  group('MessageRepository', () {
    late MessageRepository repo;
    setUp(() => repo = MessageRepository(client));

    test('sendMessage does not send senderId', () async {
      await repo.sendMessage(senderId: 'me', receiverId: 'them', text: 'Hi!');
      expect((last().method, last().path), ('POST', '/messages'));
      expect(last().data, {'receiverId': 'them', 'text': 'Hi!'});
    });

    test('sendMessage sends type and payload only when given', () async {
      await repo.sendMessage(
        senderId: 'me',
        receiverId: 'them',
        text: 'Trip',
        type: 'itinerary',
        payload: {'v': 1},
      );
      expect(last().data, {
        'receiverId': 'them',
        'text': 'Trip',
        'type': 'itinerary',
        'payload': {'v': 1},
      });
    });
    test('fetchConversation reads type and payload, defaulting to text', () async {
      answer(200, {
        'success': true,
        'data': [
          {'_id': 'm1', 'conversationId': 'a_b', 'senderId': 'a', 'receiverId': 'b', 'text': 'Hi', 'createdAt': start.toIso8601String()},
          {
            '_id': 'm2',
            'conversationId': 'a_b',
            'senderId': 'a',
            'receiverId': 'b',
            'text': 'Trip',
            'type': 'itinerary',
            'payload': {'v': 1},
            'createdAt': start.toIso8601String(),
          },
        ],
      });
      final messages = await repo.fetchConversation(userId: 'a', otherUserId: 'b');
      expect(messages[0].type, 'text');
      expect(messages[0].payload, isNull);
      expect(messages[1].type, 'itinerary');
      expect(messages[1].payload, {'v': 1});
    });
    test('fetchConversation parses messages', () async {
      answer(200, {
        'success': true,
        'data': [
          {'_id': 'm1', 'conversationId': 'a_b', 'senderId': 'a', 'receiverId': 'b', 'text': 'Hi', 'createdAt': start.toIso8601String()},
        ],
      });
      final messages = await repo.fetchConversation(userId: 'a', otherUserId: 'b');
      expect((last().method, last().path), ('GET', '/messages/b'));
      expect(messages.single.text, 'Hi');
    });

    test('fetchConversation sends after only when given', () async {
      answer(200, {'success': true, 'data': []});
      await repo.fetchConversation(userId: 'a', otherUserId: 'b');
      expect(last().query.containsKey('after'), isFalse);

      await repo.fetchConversation(
        userId: 'a',
        otherUserId: 'b',
        after: DateTime.utc(2026, 3, 1, 10, 30, 15, 250),
      );
      expect((last().method, last().path), ('GET', '/messages/b'));
      expect(last().query, {'after': '2026-03-01T10:30:15.250Z'});
    });

    test('sendMessage returns the stored message', () async {
      answer(201, {
        'success': true,
        'data': {'_id': 'm9', 'conversationId': 'a_b', 'senderId': 'a', 'receiverId': 'b', 'text': 'Hi!', 'createdAt': start.toIso8601String()},
      });
      final sent = await repo.sendMessage(senderId: 'a', receiverId: 'b', text: 'Hi!');
      expect(sent?.id, 'm9');
      expect(sent?.createdAt, start);
    });

    test('sendMessage returns null when the response has no data', () async {
      answer(201, {'success': true});
      expect(await repo.sendMessage(senderId: 'a', receiverId: 'b', text: 'Hi!'), isNull);
    });

    test('a refused message carries the backend message', () async {
      answer(403, {'success': false, 'message': "This traveler isn't accepting new messages"});
      await expectLater(
        repo.sendMessage(senderId: 'me', receiverId: 'them', text: 'Hi'),
        throwsAppException("This traveler isn't accepting new messages"),
      );
    });
  });

  group('DiscoveryRepository', () {
    late DiscoveryRepository repo;
    setUp(() => repo = DiscoveryRepository(client));

    test('updateLocation leaves out null fields', () async {
      await repo.updateLocation(userId: 'u1', isDiscoverable: false);
      expect((last().method, last().path), ('PUT', '/users/location'));
      expect(last().data, {'isDiscoverable': false});

      await repo.updateLocation(userId: 'u1', lat: 15.5, lng: 73.8);
      expect(last().data, {'lat': 15.5, 'lng': 73.8});
    });

    test('fetchNearbyTravelers parses travelers', () async {
      answer(200, {
        'success': true,
        'data': [
          {'userId': 'u2', 'username': 'ravi', 'distanceKm': 3},
        ],
      });
      final travelers = await repo.fetchNearbyTravelers(userId: 'u1', radiusKm: 25);
      expect((last().method, last().path), ('GET', '/travelers/nearby'));
      expect(last().query, {'radiusKm': 25.0});
      expect(travelers.single.distanceKm, 3.0);
    });

    test('success:false gives an empty list', () async {
      answer(200, {'success': false, 'message': 'Turn on discoverability first'});
      expect(await repo.fetchNearbyTravelers(userId: 'u1'), isEmpty);
    });
  });

  group('AccountRepository', () {
    late AccountRepository repo;
    setUp(() => repo = AccountRepository(client));

    test('changePassword saves the new tokens', () async {
      answer(200, {'success': true, 'accessToken': 'access-2', 'refreshToken': 'refresh-2'});

      await repo.changePassword(currentPassword: 'old-password', newPassword: 'new-password');

      expect((last().method, last().path), ('POST', '/account/change-password'));
      expect(last().data, {'currentPassword': 'old-password', 'newPassword': 'new-password'});
      expect(await TokenStorage.instance.accessToken, 'access-2');
      expect(await TokenStorage.instance.refreshToken, 'refresh-2');
    });

    test('changePassword with a wrong password keeps the old tokens', () async {
      answer(400, {'success': false, 'message': 'Incorrect password'});
      await expectLater(
        repo.changePassword(currentPassword: 'x', newPassword: 'new-password'),
        throwsAppException('Incorrect password'),
      );
      expect(await TokenStorage.instance.accessToken, 'old-access');
    });

    test('deleteAccount sends the password', () async {
      await repo.deleteAccount(password: 'password123');
      expect((last().method, last().path), ('DELETE', '/account'));
      expect(last().data, {'password': 'password123'});
    });

    test('resetPassword returns the remaining recovery codes', () async {
      answer(200, {'success': true, 'recoveryCodesRemaining': 5});
      final remaining = await repo.resetPassword(
        userEmail: 'asha@example.com',
        recoveryCode: 'ABCD-EFGH',
        newPassword: 'new-password',
      );
      expect((last().method, last().path), ('POST', '/reset-password'));
      expect(last().data, {
        'userEmail': 'asha@example.com',
        'recoveryCode': 'ABCD-EFGH',
        'newPassword': 'new-password',
      });
      expect(remaining, 5);
    });
  });

  group('WeatherRepository', () {
    late WeatherRepository repo;
    setUp(() => repo = WeatherRepository(client));

    test('fetchForecastByCity parses daily summaries', () async {
      answer(200, {
        'success': true,
        'data': {
          'cityName': 'Goa',
          'days': [
            {'date': '2026-06-02', 'minC': 24.5, 'maxC': 31, 'rainChance': 0.8, 'rainMm': 4.2, 'condition': 'Rain'},
            {'date': 'not a date', 'minC': 1, 'maxC': 2},
            {'date': '2026-06-03', 'minC': 23, 'maxC': 29},
          ],
        },
      });
      final forecast = await repo.fetchForecastByCity('Goa');
      expect(last().path, '/weather/forecast');
      expect(last().query, {'city': 'Goa'});
      expect(forecast.cityName, 'Goa');
      expect(forecast.days, hasLength(2));
      final first = forecast.days.first;
      expect(first.date, DateTime.utc(2026, 6, 2));
      expect(first.minC, 24.5);
      expect(first.maxC, 31);
      expect(first.rainChance, 0.8);
      expect(first.rainMm, 4.2);
      expect(first.condition, 'Rain');
      expect(forecast.days[1].rainChance, 0);
      expect(forecast.days[1].condition, '');
    });

    test('fetchForecastByCity surfaces the server message', () async {
      answer(200, {'success': false, 'message': 'Weather is not configured on this server'});
      await expectLater(
        repo.fetchForecastByCity('Goa'),
        throwsA(isA<AppException>().having((e) => e.message, 'message', contains('not configured'))),
      );
    });
  });

  group('CurrencyRepository', () {
    late CurrencyRepository repo;
    setUp(() => repo = CurrencyRepository(client));

    final rates = {'USD': 1, 'INR': 80, 'EUR': 0.5};

    test('convert goes through USD', () {
      final usdRates = {'USD': 1.0, 'INR': 80.0, 'EUR': 0.5};
      expect(repo.convert(amount: 100, from: 'INR', to: 'USD', usdBaseRates: usdRates), 1.25);
      expect(repo.convert(amount: 160, from: 'INR', to: 'EUR', usdBaseRates: usdRates), 1.0);
      expect(repo.convert(amount: 7, from: 'EUR', to: 'EUR', usdBaseRates: usdRates), 7);
      // Unknown currency: no result, rather than the amount unconverted.
      expect(repo.convert(amount: 7, from: 'XYZ', to: 'USD', usdBaseRates: usdRates), isNull);
    });
    test('sumIn leaves out currencies without a rate', () {
      final expenses = [
        Expense(id: 'e1', title: 'Hotel', amount: 100, currency: 'INR', date: start),
        Expense(id: 'e2', title: 'Taxi', amount: 2, currency: 'USD', date: start),
        Expense(id: 'e3', title: 'Snacks', amount: 5, currency: 'XYZ', date: start),
      ];
      final withRates = repo.sumIn(
        currency: 'INR',
        expenses: expenses,
        usdBaseRates: {'USD': 1, 'INR': 80},
      );
      expect(withRates.total, 260);
      expect(withRates.unconverted, {'XYZ'});
      // No rates yet (loading or failed): only the INR expense counts.
      final noRates = repo.sumIn(currency: 'INR', expenses: expenses, usdBaseRates: {});
      expect(noRates.total, 100);
      expect(noRates.unconverted, {'USD', 'XYZ'});
    });

    test('fetchUsdBaseRates is cached until forceRefresh', () async {
      answer(200, {'base': 'USD', 'rates': rates});

      final first = await repo.fetchUsdBaseRates();
      final second = await repo.fetchUsdBaseRates();

      expect(first, {'USD': 1.0, 'INR': 80.0, 'EUR': 0.5});
      expect(second, first);
      expect(adapter.to('/currency/rates'), hasLength(1));

      await repo.fetchUsdBaseRates(forceRefresh: true);
      expect(adapter.to('/currency/rates'), hasLength(2));
    });

    test('fetchUsdBaseRates returns {} when rates are missing', () async {
      answer(200, {'success': true});
      expect(await repo.fetchUsdBaseRates(), isEmpty);
    });

    test('fetchCurrencyNames maps names to strings and caches them', () async {
      answer(200, {'INR': 'Indian Rupee', 'USD': 'United States Dollar'});

      final names = await repo.fetchCurrencyNames();
      await repo.fetchCurrencyNames();

      expect(last().path, '/currency/currencies');
      expect(names, {'INR': 'Indian Rupee', 'USD': 'United States Dollar'});
      expect(adapter.to('/currency/currencies'), hasLength(1));
    });
  });
}
