import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:packurbag/data/app_config.dart';
import 'package:packurbag/providers/forced_update_provider.dart';
import 'package:packurbag/providers/update_providers.dart';

class _FakeRepo extends AppConfigRepository {
  _FakeRepo(this.answers);
  final List<AppConfigAnswer?> answers;
  int calls = 0;

  @override
  Future<AppConfigAnswer?> fetch() async {
    final index = calls < answers.length ? calls : answers.length - 1;
    calls++;
    return answers[index];
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  var now = DateTime(2026, 1, 1, 12);

  ProviderContainer make(_FakeRepo repo, {String installed = '1.3.0'}) {
    final container = ProviderContainer(overrides: [
      appConfigRepositoryProvider.overrideWithValue(repo),
      installedVersionProvider.overrideWith((ref) async => installed),
      forcedUpdateClockProvider.overrideWithValue(() => now),
    ]);
    addTearDown(container.dispose);
    return container;
  }

  Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 20));

  setUp(() => now = DateTime(2026, 1, 1, 12));

  test('blocked when the installed version is below the minimum', () async {
    final c = make(_FakeRepo([const AppConfigAnswer('1.4.0')]));
    expect(c.read(forcedUpdateProvider).blocked, isFalse);
    await settle();
    expect(c.read(forcedUpdateProvider).blocked, isTrue);
    expect(c.read(forcedUpdateProvider).minVersion, '1.4.0');
  });

  test('not blocked at or above the minimum, or with no minimum', () async {
    final equal = make(_FakeRepo([const AppConfigAnswer('1.3.0')]));
    equal.read(forcedUpdateProvider);
    await settle();
    expect(equal.read(forcedUpdateProvider).blocked, isFalse);

    final none = make(_FakeRepo([const AppConfigAnswer(null)]));
    none.read(forcedUpdateProvider);
    await settle();
    expect(none.read(forcedUpdateProvider).blocked, isFalse);
  });

  test('not blocked when the server cannot be read (fails open)', () async {
    final c = make(_FakeRepo([null]));
    c.read(forcedUpdateProvider);
    await settle();
    expect(c.read(forcedUpdateProvider).blocked, isFalse);
  });

  test('an unreachable server later keeps the state it had', () async {
    final repo = _FakeRepo([const AppConfigAnswer('1.4.0'), null]);
    final c = make(repo);
    c.read(forcedUpdateProvider);
    await settle();
    now = now.add(const Duration(hours: 2));
    await c.read(forcedUpdateProvider.notifier).onResumed();
    expect(repo.calls, 2);
    expect(c.read(forcedUpdateProvider).blocked, isTrue);
  });

  test('resume re-checks after an hour, not before', () async {
    final repo = _FakeRepo([const AppConfigAnswer(null), const AppConfigAnswer('1.4.0')]);
    final c = make(repo);
    c.read(forcedUpdateProvider);
    await settle();
    expect(repo.calls, 1);

    now = now.add(const Duration(minutes: 59));
    await c.read(forcedUpdateProvider.notifier).onResumed();
    expect(repo.calls, 1);
    expect(c.read(forcedUpdateProvider).blocked, isFalse);

    now = now.add(const Duration(minutes: 2));
    await c.read(forcedUpdateProvider.notifier).onResumed();
    expect(repo.calls, 2);
    expect(c.read(forcedUpdateProvider).blocked, isTrue);
  });

  test('the server lifting the minimum unblocks', () async {
    final repo = _FakeRepo([const AppConfigAnswer('1.4.0'), const AppConfigAnswer(null)]);
    final c = make(repo);
    c.read(forcedUpdateProvider);
    await settle();
    expect(c.read(forcedUpdateProvider).blocked, isTrue);
    await c.read(forcedUpdateProvider.notifier).check();
    expect(c.read(forcedUpdateProvider).blocked, isFalse);
  });
}
