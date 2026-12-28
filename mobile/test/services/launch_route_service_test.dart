import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:packurbag/models/user.dart';
import 'package:packurbag/providers/auth_provider.dart';
import 'package:packurbag/providers/repository_providers.dart';
import 'package:packurbag/services/launch_route_service.dart';
import 'package:packurbag/services/notification_service.dart';
import '../helpers/fake_api.dart';

class _SignedIn extends AuthNotifier {
  @override
  Future<User?> build() async => const User(id: 'u1', username: 'asha', userEmail: 'a@b.c');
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
  const channel = MethodChannel(LaunchRouteService.launchChannelName);
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late String? initialAction;
  late List<String> calls;

  setUp(() {
    setUpStorage();
    calls = [];
    initialAction = null;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      if (call.method == 'getInitialAction') return initialAction;
      return null;
    });
  });

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  Future<void> sendFromNative(String method) async {
    await messenger.handlePlatformMessage(
      channel.name,
      const StandardMethodCodec().encodeMethodCall(MethodCall(method)),
      (_) {},
    );
  }

  test('an initial sos action is reported once', () async {
    initialAction = 'sos';
    final routes = <String>[];
    await LaunchRouteService(onRoute: routes.add).start();
    expect(routes, ['sos']);
    expect(calls, ['getInitialAction']);
  });

  test('no initial action does nothing', () async {
    final routes = <String>[];
    await LaunchRouteService(onRoute: routes.add).start();
    expect(routes, isEmpty);
  });

  test('an unknown initial action is ignored', () async {
    initialAction = 'call-someone';
    final routes = <String>[];
    await LaunchRouteService(onRoute: routes.add).start();
    expect(routes, isEmpty);
  });

  test('openSos while the app runs is reported, other calls are not', () async {
    final routes = <String>[];
    await LaunchRouteService(onRoute: routes.add).start();
    await sendFromNative('openSos');
    await sendFromNative('somethingElse');
    expect(routes, ['sos']);
  });

  test('a missing native side is not an error', () async {
    messenger.setMockMethodCallHandler(channel, null);
    await LaunchRouteService(onRoute: (_) {}).start();
  });

  group('pending route', () {
    ProviderContainer containerWith(AuthNotifier Function() auth) {
      final container = ProviderContainer(overrides: [
        authProvider.overrideWith(auth),
        notificationServiceProvider.overrideWithValue(NotificationService(supported: false)),
      ]);
      addTearDown(container.dispose);
      return container;
    }

    test('a launch while signed in is kept and consumed once', () async {
      initialAction = 'sos';
      final container = containerWith(_SignedIn.new);
      await container.read(authProvider.future);
      container.read(launchRouteServiceProvider);
      await pumpEventQueue();
      expect(container.read(pendingLaunchRouteProvider), 'sos');
      expect(container.read(pendingLaunchRouteProvider.notifier).consume(), 'sos');
      expect(container.read(pendingLaunchRouteProvider), isNull);
      expect(container.read(pendingLaunchRouteProvider.notifier).consume(), isNull);
    });

    test('a launch while signed out is dropped', () async {
      initialAction = 'sos';
      final container = containerWith(_SignedOut.new);
      await container.read(authProvider.future);
      container.read(launchRouteServiceProvider);
      await pumpEventQueue();
      expect(container.read(pendingLaunchRouteProvider), isNull);
    });

    test('a launch while the session is still restoring is kept, then dropped if sign-in fails', () async {
      initialAction = 'sos';
      final container = containerWith(_Loading.new);
      container.read(launchRouteServiceProvider);
      await pumpEventQueue();
      expect(container.read(pendingLaunchRouteProvider), 'sos');
    });

    test('the check-in alert asks for the same pending route', () async {
      final container = containerWith(_SignedIn.new);
      await container.read(authProvider.future);
      container.read(launchRouteServiceProvider);
      await pumpEventQueue();
      expect(container.read(pendingLaunchRouteProvider), isNull);
      container.read(notificationServiceProvider).onSosRequested!();
      expect(container.read(pendingLaunchRouteProvider), 'sos');
    });
  });
}
