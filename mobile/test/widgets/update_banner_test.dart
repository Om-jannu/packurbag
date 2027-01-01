import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:packurbag/data/update_checker.dart';
import 'package:packurbag/providers/update_providers.dart';
import 'package:packurbag/widgets/update_banner.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/fake_api.dart';

const _apk = 'https://github.com/Om-jannu/packurbag/releases/download/v1.5.0/packurbag.apk';

Map<String, Object?> _release() => {
      'tag_name': 'v1.5.0',
      'html_url': 'https://github.com/Om-jannu/packurbag/releases/tag/v1.5.0',
      'body': '<b>Fixes</b> <a href="https://evil.example">click</a>\n- better maps',
      'assets': [
        {'name': 'packurbag.apk', 'browser_download_url': _apk},
      ],
    };

void main() {
  late FakeAdapter adapter;
  late List<Uri> opened;
  late ProviderContainer container;

  Future<void> pumpBanner(WidgetTester tester) async {
    setUpStorage();
    adapter = FakeAdapter((o) async => json(200, _release()));
    opened = [];
    container = ProviderContainer(overrides: [
      updateDioProvider.overrideWithValue(Dio()..httpClientAdapter = adapter),
      installedVersionProvider.overrideWith((ref) async => '1.4.0'),
      supportedAbisProvider.overrideWith((ref) async => ['arm64-v8a']),
      urlOpenerProvider.overrideWithValue((uri) async {
        opened.add(uri);
        return true;
      }),
    ]);
    addTearDown(container.dispose);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: const MaterialApp(home: Scaffold(body: UpdateBanner())),
    ));
  }

  Future<void> showBanner(WidgetTester tester) async {
    await pumpBanner(tester);
    await tester.runAsync(
      () => container.read(updateControllerProvider.notifier).checkOnLaunch(),
    );
    await tester.pump();
  }

  testWidgets('shows nothing until a newer version is found', (tester) async {
    await pumpBanner(tester);
    expect(find.textContaining('Update available'), findsNothing);
  });

  testWidgets('shows the banner for a newer version', (tester) async {
    await showBanner(tester);
    expect(find.text('Update available: 1.5.0'), findsOneWidget);
    expect(find.text('Download'), findsOneWidget);
    expect(find.text("What's new"), findsOneWidget);
    expect(find.text('Later'), findsOneWidget);
    expect(find.text('Skip this version'), findsOneWidget);
  });

  testWidgets('Later hides the banner without skipping the version', (tester) async {
    await showBanner(tester);
    await tester.tap(find.text('Later'));
    await tester.pump();
    expect(find.textContaining('Update available'), findsNothing);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(updateSkippedVersionKey), isNull);
  });

  testWidgets('Skip this version hides it and stores the version', (tester) async {
    await showBanner(tester);
    await tester.runAsync(() async {
      await tester.tap(find.text('Skip this version'));
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pump();
    expect(find.textContaining('Update available'), findsNothing);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(updateSkippedVersionKey), '1.5.0');
  });

  testWidgets("What's new shows the notes as plain text", (tester) async {
    await showBanner(tester);
    await tester.tap(find.text("What's new"));
    await tester.pumpAndSettle();
    expect(find.text("What's new in 1.5.0"), findsOneWidget);
    expect(
      find.text('<b>Fixes</b> <a href="https://evil.example">click</a>\n- better maps'),
      findsOneWidget,
    );
    expect(opened, isEmpty);
  });

  testWidgets('Download opens the chosen URL through the launcher', (tester) async {
    await showBanner(tester);
    await tester.runAsync(() async {
      await tester.tap(find.text('Download'));
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    expect(opened, [Uri.parse(_apk)]);
  });

  testWidgets('Download in the sheet uses the same URL', (tester) async {
    await showBanner(tester);
    await tester.tap(find.text("What's new"));
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await tester.tap(find.widgetWithText(OutlinedButton, 'Download'));
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    expect(opened, [Uri.parse(_apk)]);
  });

  testWidgets('the banner and the sheet offer Install next to Download', (tester) async {
    await showBanner(tester);
    expect(find.widgetWithText(FilledButton, 'Install'), findsOneWidget);
    await tester.tap(find.text("What's new"));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(FilledButton, 'Install'), findsNWidgets(2));
    expect(find.widgetWithText(OutlinedButton, 'Download'), findsOneWidget);
  });

  testWidgets('without a matching APK only Download is offered', (tester) async {
    await pumpBanner(tester);
    container.read(updateControllerProvider.notifier).state = UpdateOffer(
      release: ReleaseInfo.tryParse(_release())!,
      downloadUrl: releasesPageUrl,
    );
    await tester.pump();
    expect(find.text('Install'), findsNothing);
    expect(find.text('Download'), findsOneWidget);
  });

  testWidgets('a link on another host is never opened', (tester) async {
    await pumpBanner(tester);
    final offer = UpdateOffer(
      release: ReleaseInfo.tryParse(_release())!,
      downloadUrl: 'https://evil.example/packurbag.apk',
    );
    final ok = await tester.runAsync(
      () => container.read(updateControllerProvider.notifier).download(offer),
    );
    expect(ok, isFalse);
    expect(opened, isEmpty);
  });

  test('the GitHub client sends the headers GitHub asks for', () {
    final c = ProviderContainer();
    addTearDown(c.dispose);
    final headers = c.read(updateDioProvider).options.headers;
    expect(headers['Accept'], 'application/vnd.github+json');
    expect(headers['User-Agent'], isNotEmpty);
  });
}
