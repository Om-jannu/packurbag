import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'data/api_client.dart';
import 'data/secure_storage_health.dart';
import 'providers/auth_provider.dart';
import 'providers/forced_update_provider.dart';
import 'providers/retry.dart';
import 'providers/secure_storage_provider.dart';
import 'providers/theme_provider.dart';
import 'providers/update_providers.dart';
import 'router.dart';
import 'services/launch_route_service.dart';
import 'services/share_intake_service.dart';
import 'services/widget_action_service.dart';
import 'theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // The font's license (SIL OFL) asks to ship with the font; this lists it
  // with Flutter's other licenses.
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks([
      'Plus Jakarta Sans',
    ], await rootBundle.loadString('assets/fonts/OFL.txt'));
  });
  // Read-only check, before anything reads or writes secure storage (the
  // ping below reads the access token, so it must come after). If data was
  // lost the vault will not make a new key and the app shows a recovery
  // message.
  final dataLost = await checkSecureStorageDataLoss();
  // Render's free instance sleeps when idle and takes 30-60 s to wake.
  // Starting the wake-up now, during the splash, shortens the wait for the
  // first real request. Nothing waits on the answer.
  unawaited(ApiClient.instance.ping());
  runApp(
    ProviderScope(
      retry: appRetry,
      overrides: [secureStorageDataLossProvider.overrideWithValue(dataLost)],
      child: const MyApp(),
    ),
  );
}

final _messengerKey = GlobalKey<ScaffoldMessengerState>();
bool _recoveryShown = false;

class MyApp extends ConsumerWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(routerProvider);
    final themeMode = ref.watch(themeModeProvider);
    if (ref.watch(secureStorageDataLossProvider) && !_recoveryShown) {
      _recoveryShown = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final messenger = _messengerKey.currentState;
        if (messenger == null) return;
        messenger.showMaterialBanner(
          MaterialBanner(
            content: const Text(secureStorageRecoveryMessage),
            actions: [
              TextButton(
                onPressed: () {
                  messenger.hideCurrentMaterialBanner();
                  router.go('/account/vault-backup');
                },
                child: const Text('Restore from vault backup'),
              ),
              TextButton(
                onPressed: messenger.hideCurrentMaterialBanner,
                child: const Text('Dismiss'),
              ),
            ],
          ),
        );
      });
    }
    // Asks our server for the minimum supported version, without waiting for
    // the answer. Fails open: if it cannot be read, nothing is blocked.
    ref.watch(forcedUpdateProvider);
    // Removes update files an earlier run left in the private cache.
    ref.watch(updateCacheSweepProvider);
    // Starts listening for the SOS tile, widget and check-in alert once the
    // router exists. They only open the SOS screen.
    ref.watch(launchRouteServiceProvider);
    // Starts listening for images shared to the app (payment screenshots).
    ref.watch(shareIntakeServiceProvider);
    // Starts listening for the trip widget's buttons (add expense, lost phone).
    ref.watch(widgetActionServiceProvider);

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
      scaffoldMessengerKey: _messengerKey,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: themeMode,
      routerConfig: router,
    );
  }
}
