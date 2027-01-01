import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:packurbag/models/user.dart';
import 'package:packurbag/providers/auth_provider.dart';
import 'package:packurbag/services/share_intake_service.dart';

import '../helpers/fake_api.dart';

const _path = '/data/user/0/com.packurbag.app/cache/shared_in/share-1.img';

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
  const channel = MethodChannel(ShareIntakeService.shareChannelName);
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late String? initialPath;
  late List<String> calls;
  late List<String> deleted;

  setUp(() {
    setUpStorage();
    calls = [];
    deleted = [];
    initialPath = null;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      if (call.method == 'getInitialSharedImage') return initialPath;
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

  group('ShareIntakeService', () {
    test('the initial path is delivered once', () async {
      initialPath = _path;
      final paths = <String>[];
      await ShareIntakeService(onPath: paths.add).start();
      expect(paths, [_path]);
      expect(calls, ['getInitialSharedImage']);
    });

    test('no initial image does nothing', () async {
      final paths = <String>[];
      await ShareIntakeService(onPath: paths.add).start();
      expect(paths, isEmpty);
    });

    test('a sharedImage call while running is delivered, other calls are not', () async {
      final paths = <String>[];
      await ShareIntakeService(onPath: paths.add).start();
      await sendFromNative('sharedImage', _path);
      await sendFromNative('sharedImage', 42);
      await sendFromNative('other', _path);
      expect(paths, [_path]);
    });

    test('a missing native side is not an error', () async {
      messenger.setMockMethodCallHandler(channel, null);
      await ShareIntakeService(onPath: (_) {}).start();
    });
  });

  group('isSharedImagePath', () {
    test('accepts only files in the shared_in cache folder', () {
      expect(isSharedImagePath(_path), isTrue);
      expect(isSharedImagePath(''), isFalse);
      expect(isSharedImagePath('share-1.img'), isFalse);
      expect(isSharedImagePath('/data/user/0/com.packurbag.app/files/secret.db'), isFalse);
      expect(isSharedImagePath('/data/x/cache/shared_in/../../files/secret'), isFalse);
      expect(isSharedImagePath('/x/shared_in'), isFalse);
    });
  });

  test('the SOS screen is never covered by a share', () {
    expect(canOpenSharedImageOver('/sos'), isFalse);
    expect(canOpenSharedImageOver('/home'), isTrue);
    expect(canOpenSharedImageOver('/trips/detail'), isTrue);
  });

  group('pending image', () {
    ProviderContainer containerWith(AuthNotifier Function() auth) {
      final container = ProviderContainer(overrides: [
        authProvider.overrideWith(auth),
        sharedImageDeleterProvider.overrideWithValue((path) async => deleted.add(path)),
      ]);
      addTearDown(container.dispose);
      return container;
    }

    test('a share while signed in is kept and consumed once', () async {
      initialPath = _path;
      final container = containerWith(_SignedIn.new);
      await container.read(authProvider.future);
      container.read(shareIntakeServiceProvider);
      await pumpEventQueue();
      expect(container.read(pendingSharedImageProvider), _path);
      expect(container.read(pendingSharedImageProvider.notifier).consume(), _path);
      expect(container.read(pendingSharedImageProvider.notifier).consume(), isNull);
    });

    test('a share while signed out is kept so it is not lost after sign-in', () async {
      initialPath = _path;
      final container = containerWith(_SignedOut.new);
      await container.read(authProvider.future);
      container.read(shareIntakeServiceProvider);
      await pumpEventQueue();
      expect(container.read(pendingSharedImageProvider), _path);
      expect(deleted, isEmpty);
    });

    test('a share while the session is restoring is kept', () async {
      initialPath = _path;
      final container = containerWith(_Loading.new);
      container.read(shareIntakeServiceProvider);
      await pumpEventQueue();
      expect(container.read(pendingSharedImageProvider), _path);
    });

    test('signing out discards the pending image and deletes the file', () async {
      initialPath = _path;
      final container = containerWith(_SignedIn.new);
      await container.read(authProvider.future);
      container.read(shareIntakeServiceProvider);
      await pumpEventQueue();
      (container.read(authProvider.notifier) as _SignedIn).signOut();
      await pumpEventQueue();
      expect(container.read(pendingSharedImageProvider), isNull);
      expect(deleted, [_path]);
    });

    test('a path outside shared_in is ignored', () async {
      initialPath = '/data/user/0/com.packurbag.app/files/secret.db';
      final container = containerWith(_SignedIn.new);
      await container.read(authProvider.future);
      container.read(shareIntakeServiceProvider);
      await pumpEventQueue();
      expect(container.read(pendingSharedImageProvider), isNull);
    });

    test('a newer share replaces the pending one and deletes the older file', () async {
      final container = containerWith(_SignedIn.new);
      await container.read(authProvider.future);
      container.read(shareIntakeServiceProvider);
      await pumpEventQueue();
      const second = '/c/cache/shared_in/share-2.img';
      await sendFromNative('sharedImage', _path);
      await sendFromNative('sharedImage', second);
      expect(container.read(pendingSharedImageProvider), second);
      expect(deleted, [_path]);
    });
  });
}
