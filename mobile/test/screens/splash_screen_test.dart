import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:packurbag/screens/splash_screen.dart';

import '../helpers/fake_api.dart';

void main() {
  setUp(setUpStorage);

  testWidgets('leaves the splash as soon as the session is known', (tester) async {
    final router = GoRouter(routes: [
      GoRoute(path: '/', builder: (context, state) => const SplashScreen()),
      GoRoute(path: '/login', builder: (context, state) => const Text('login stub')),
      GoRoute(path: '/home', builder: (context, state) => const Text('home stub')),
    ]);
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ProviderScope(child: MaterialApp.router(routerConfig: router)),
    );

    expect(splashMinDuration, Duration.zero);
    await tester.pumpAndSettle();
    // No saved session, so the splash goes to sign-in.
    expect(find.text('login stub'), findsOneWidget);
  });
}
