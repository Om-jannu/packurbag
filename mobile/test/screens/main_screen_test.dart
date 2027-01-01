import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:packurbag/models/user.dart';
import 'package:packurbag/providers/auth_provider.dart';
import 'package:packurbag/providers/repository_providers.dart';
import 'package:packurbag/screens/main_screen.dart';
import 'package:packurbag/services/notification_service.dart';
import 'package:packurbag/theme/app_theme.dart';

import '../helpers/fake_api.dart';

class _SignedIn extends AuthNotifier {
  @override
  Future<User?> build() async => const User(id: 'u1', username: 'asha', userEmail: 'a@b.c');
}

void main() {
  testWidgets('main screen shows the bottom navigation and switches tabs', (tester) async {
    setUpStorage(secure: storedTokens());
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('plugins.flutter.io/quick_actions'), (_) async => null);
    addTearDown(() => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('plugins.flutter.io/quick_actions'), null));
    tester.view.physicalSize = const Size(800, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final router = GoRouter(
      initialLocation: '/home',
      routes: [
        StatefulShellRoute.indexedStack(
          builder: (context, state, shell) => MainScreen(navigationShell: shell),
          branches: [
            for (final name in ['home', 'trips', 'translate', 'nearby', 'profile'])
              StatefulShellBranch(routes: [
                GoRoute(path: '/$name', builder: (c, s) => Center(child: Text('page-$name'))),
              ]),
          ],
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authProvider.overrideWith(_SignedIn.new),
          notificationServiceProvider.overrideWithValue(NotificationService(supported: false)),
        ],
        child: MaterialApp.router(theme: AppTheme.light(), routerConfig: router),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    for (final label in ['Home', 'Trips', 'Translate', 'Nearby', 'Profile']) {
      expect(find.text(label), findsOneWidget);
    }
    expect(find.text('page-home'), findsOneWidget);

    await tester.tap(find.text('Trips'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('page-trips'), findsOneWidget);
  });
}
