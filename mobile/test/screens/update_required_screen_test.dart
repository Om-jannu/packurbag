import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:packurbag/data/app_config.dart';
import 'package:packurbag/data/update_checker.dart';
import 'package:packurbag/providers/forced_update_provider.dart';
import 'package:packurbag/providers/update_providers.dart';
import 'package:packurbag/router.dart';
import 'package:packurbag/screens/update_required_screen.dart';
import 'package:packurbag/services/launch_route_service.dart';

import '../helpers/fake_api.dart';

const _apk = 'https://github.com/Om-jannu/packurbag/releases/download/v1.5.0/packurbag.apk';

Map<String, Object?> _release() => {
      'tag_name': 'v1.5.0',
      'html_url': 'https://github.com/Om-jannu/packurbag/releases/tag/v1.5.0',
      'body': '',
      'assets': [
        {'name': 'packurbag.apk', 'browser_download_url': _apk, 'size': 100},
      ],
    };

class _NoAnswer extends AppConfigRepository {
  @override
  Future<AppConfigAnswer?> fetch() async => null;
}

void main() {
  late List<Uri> opened;
  late List<String> pushed;
  late ProviderContainer container;

  Future<void> pump(WidgetTester tester, {required bool githubUp}) async {
    setUpStorage();
    opened = [];
    pushed = [];
    final adapter = FakeAdapter(
      githubUp ? (o) async => json(200, _release()) : unreachable,
    );
    final router = GoRouter(
      initialLocation: '/update-required',
      routes: [
        GoRoute(path: '/update-required', builder: (c, s) => const UpdateRequiredScreen()),
        for (final path in [
          '/sos',
          '/safety/emergency-card',
          '/safety/lost-phone',
          '/safety/emergency-numbers',
        ])
          GoRoute(
            path: path,
            builder: (c, s) {
              pushed.add(path);
              return Scaffold(body: Text('screen $path'));
            },
          ),
      ],
    );
    container = ProviderContainer(overrides: [
      updateDioProvider.overrideWithValue(Dio()..httpClientAdapter = adapter),
      installedVersionProvider.overrideWith((ref) async => '1.3.0'),
      supportedAbisProvider.overrideWith((ref) async => ['arm64-v8a']),
      routerProvider.overrideWithValue(router),
      appConfigRepositoryProvider.overrideWithValue(_NoAnswer()),
      urlOpenerProvider.overrideWithValue((uri) async {
        opened.add(uri);
        return true;
      }),
    ]);
    addTearDown(container.dispose);
    tester.view.physicalSize = const Size(800, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(routerConfig: router),
    ));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  testWidgets('explains, offers Install and Download, and lists safety tools', (tester) async {
    await pump(tester, githubUp: true);
    expect(find.text('Please update Packurbag'), findsOneWidget);
    expect(find.textContaining('This version (1.3.0) is no longer supported'), findsOneWidget);
    expect(find.textContaining('Install 1.5.0 or newer'), findsOneWidget);
    expect(find.textContaining('Your trips and documents stay on the phone'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Install'), findsOneWidget);
    expect(find.widgetWithText(OutlinedButton, 'Download'), findsOneWidget);
    expect(find.text('Check again'), findsOneWidget);
    for (final label in ['SOS', 'Emergency card', 'Lost-phone card', 'Emergency numbers']) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
  });

  testWidgets('safety rows open the right screens', (tester) async {
    await pump(tester, githubUp: true);
    final routes = {
      'Emergency card': '/safety/emergency-card',
      'Lost-phone card': '/safety/lost-phone',
      'Emergency numbers': '/safety/emergency-numbers',
      'SOS': '/sos',
    };
    for (final entry in routes.entries) {
      pushed.clear();
      await tester.tap(find.text(entry.key));
      await tester.pumpAndSettle();
      expect(pushed, contains(entry.value), reason: entry.key);
      container.read(routerProvider).pop();
      await tester.pumpAndSettle();
      // The SOS shortcut ignores a second tap within a second.
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 1100)));
    }
  });

  testWidgets('falls back to the releases page when GitHub is unreachable', (tester) async {
    await pump(tester, githubUp: false);
    expect(find.text('Install'), findsNothing);
    await tester.runAsync(() async {
      await tester.tap(find.widgetWithText(OutlinedButton, 'Download'));
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    expect(opened, [Uri.parse(releasesPageUrl)]);
  });

  testWidgets('a pending SOS request opens the SOS screen while blocked', (tester) async {
    await pump(tester, githubUp: true);
    container.read(pendingLaunchRouteProvider.notifier).request(sosLaunchRoute);
    await tester.pumpAndSettle();
    expect(pushed, contains('/sos'));
    expect(container.read(pendingLaunchRouteProvider), isNull);
  });
}
