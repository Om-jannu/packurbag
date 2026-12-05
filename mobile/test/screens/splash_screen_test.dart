import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:packurbag/screens/splash_screen.dart';

import '../helpers/fake_api.dart';

void main() {
  setUp(() => setUpStorage());

  testWidgets('leaves the splash after splashMinDuration, not 2 s', (tester) async {
    final router = GoRouter(routes: [
      GoRoute(path: '/', builder: (context, state) => const SplashScreen()),
      GoRoute(path: '/login', builder: (context, state) => const Text('login stub')),
      GoRoute(path: '/home', builder: (context, state) => const Text('home stub')),
    ]);
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ProviderScope(child: MaterialApp.router(routerConfig: router)),
    );

    expect(splashMinDuration, const Duration(milliseconds: 500));

    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('login stub'), findsNothing);
    expect(find.byType(SplashScreen), findsOneWidget);

    await tester.pump(splashMinDuration);
    await tester.pumpAndSettle();
    // No saved session, so the splash goes to sign-in.
    expect(find.text('login stub'), findsOneWidget);
  });
}
