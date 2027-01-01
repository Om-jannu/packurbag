import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:packurbag/models/user.dart';
import 'package:packurbag/providers/auth_provider.dart';
import 'package:packurbag/services/widget_action_service.dart';

import '../helpers/fake_api.dart';

class _SignedIn extends AuthNotifier {
  @override
  Future<User?> build() async => const User(id: 'u1', username: 'asha', userEmail: 'a@b.c');

  void signOut() => state = const AsyncData(null);
}

class _SignedOut extends AuthNotifier {
  @override
  Future<User?> build() async => null;
}

class _Loading extends AuthNotifier {
  @override
  Future<User?> build() => Future<User?>.delayed(const Duration(days: 1));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel(WidgetActionService.widgetActionChannelName);
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late String? initial;
  late List<String> calls;

  setUp(() {
    setUpStorage();
    calls = [];
    initial = null;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      if (call.method == 'getInitialAction') return initial;
      return null;
    });
  });
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  Future<void> sendFromNative(String method, Object? arguments) async {
    await messenger.handlePlatformMessage(
      channel.name,
      const StandardMethodCodec().encodeMethodCall(MethodCall(method, arguments)),
      (_) {},
    );
  }

  group('WidgetActionService', () {
    test('the initial action is delivered once', () async {
      initial = widgetActionAddExpense;
      final actions = <String>[];
      await WidgetActionService(onAction: actions.add).start();
      expect(actions, [widgetActionAddExpense]);
      expect(calls, ['getInitialAction']);
    });

    test('an unknown initial action or none does nothing', () async {
      final actions = <String>[];
      await WidgetActionService(onAction: actions.add).start();
      initial = 'format_disk';
      await WidgetActionService(onAction: actions.add).start();
      expect(actions, isEmpty);
    });

    test('a widgetAction call while running is delivered, unknown ones are not', () async {
      final actions = <String>[];
      await WidgetActionService(onAction: actions.add).start();
      await sendFromNative('widgetAction', widgetActionLostPhone);
      await sendFromNative('widgetAction', 'sos');
      await sendFromNative('widgetAction', 7);
      await sendFromNative('other', widgetActionLostPhone);
      expect(actions, [widgetActionLostPhone]);
    });

    test('a missing native side is not an error', () async {
      messenger.setMockMethodCallHandler(channel, null);
      await WidgetActionService(onAction: (_) {}).start();
    });
  });

  group('widgetActionServiceProvider', () {
    test('signed in: the request is kept until consumed, once', () async {
      initial = widgetActionAddExpense;
      final container = ProviderContainer(overrides: [authProvider.overrideWith(_SignedIn.new)]);
      addTearDown(container.dispose);
      await container.read(authProvider.future);
      container.read(widgetActionServiceProvider);
      await Future<void>.delayed(Duration.zero);
      expect(container.read(pendingWidgetActionProvider), widgetActionAddExpense);
      expect(container.read(pendingWidgetActionProvider.notifier).consume(), widgetActionAddExpense);
      expect(container.read(pendingWidgetActionProvider.notifier).consume(), isNull);
    });

    test('signed out: the request is dropped', () async {
      initial = widgetActionAddExpense;
      final container = ProviderContainer(overrides: [authProvider.overrideWith(_SignedOut.new)]);
      addTearDown(container.dispose);
      await container.read(authProvider.future);
      container.read(widgetActionServiceProvider);
      await Future<void>.delayed(Duration.zero);
      expect(container.read(pendingWidgetActionProvider), isNull);
    });

    test('while the session is still restoring the request is kept', () async {
      initial = widgetActionLostPhone;
      final container = ProviderContainer(overrides: [authProvider.overrideWith(_Loading.new)]);
      addTearDown(container.dispose);
      container.read(widgetActionServiceProvider);
      await Future<void>.delayed(Duration.zero);
      expect(container.read(pendingWidgetActionProvider), widgetActionLostPhone);
    });

    test('signing out discards a pending request', () async {
      final container = ProviderContainer(overrides: [authProvider.overrideWith(_SignedIn.new)]);
      addTearDown(container.dispose);
      await container.read(authProvider.future);
      container.read(widgetActionServiceProvider);
      container.read(pendingWidgetActionProvider.notifier).request(widgetActionAddExpense);
      (container.read(authProvider.notifier) as _SignedIn).signOut();
      await Future<void>.delayed(Duration.zero);
      expect(container.read(pendingWidgetActionProvider), isNull);
    });
  });

  test('the SOS screen is never covered', () {
    expect(canOpenWidgetActionOver('/sos'), isFalse);
    expect(canOpenWidgetActionOver('/home'), isTrue);
  });
}
