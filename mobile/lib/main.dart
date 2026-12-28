import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'data/api_client.dart';
import 'providers/auth_provider.dart';
import 'providers/retry.dart';
import 'providers/theme_provider.dart';
import 'router.dart';
import 'services/launch_route_service.dart';
import 'theme/app_theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // Render's free instance sleeps when idle and takes 30-60 s to wake.
  // Starting the wake-up now, during the splash, shortens the wait for the
  // first real request. Nothing waits on the answer.
  unawaited(ApiClient.instance.ping());
  // The font's license (SIL OFL) asks to ship with the font; this lists it
  // with Flutter's other licenses.
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks(
      ['Plus Jakarta Sans'],
      await rootBundle.loadString('assets/fonts/OFL.txt'),
    );
  });
  runApp(const ProviderScope(retry: appRetry, child: MyApp()));
}

class MyApp extends ConsumerWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(routerProvider);
    final themeMode = ref.watch(themeModeProvider);
    // Starts listening for the SOS tile, widget and check-in alert once the
    // router exists. They only open the SOS screen.
    ref.watch(launchRouteServiceProvider);

    // A refresh call failing (dead/revoked refresh token) fires from deep
    // inside a background API call, with no BuildContext to navigate with —
    // clearing the session here is enough; the router's own redirect (see
    // router.dart) reacts to that state change and bounces to /login.
    ApiClient.instance.onUnauthorized = () {
      ref.read(authProvider.notifier).clearSessionLocally();
    };

    return MaterialApp.router(
      title: 'Packurbag',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: themeMode,
      routerConfig: router,
    );
  }
}
