import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:packurbag/main.dart';
import 'package:packurbag/models/user.dart';
import 'package:packurbag/pages/login_page.dart';
import 'package:packurbag/providers/auth_provider.dart';
import 'package:packurbag/providers/forced_update_provider.dart';
import 'package:packurbag/theme/app_theme.dart';

import '../helpers/fake_api.dart';

class _SignedOut extends AuthNotifier {
  @override
  Future<User?> build() async => null;
}

class _NotBlocked extends ForcedUpdateController {
  @override
  ForcedUpdateState build() => const ForcedUpdateState();
}

/// Pumps the real [MyApp] (real router, real theme) and waits for the splash
/// to hand over to the sign-in page. Nothing in it is replaced except the
/// signed-out session and the version check's network call.
Future<void> pumpRealApp(WidgetTester tester, {Brightness? platformBrightness}) async {
  setUpStorage();
  if (platformBrightness != null) {
    tester.platformDispatcher.platformBrightnessTestValue = platformBrightness;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
  }
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        authProvider.overrideWith(_SignedOut.new),
        forcedUpdateProvider.overrideWith(_NotBlocked.new),
      ],
      child: const MyApp(),
    ),
  );
  await tester.pump(const Duration(seconds: 1));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the real app reaches the sign-in page through the real router', (tester) async {
    await pumpRealApp(tester);
    expect(find.byType(LoginPage), findsOneWidget);
    expect(GoRouter.of(tester.element(find.byType(LoginPage))).state.matchedLocation, '/login');
  });

  testWidgets('screens below the real app see the app theme, not a default one', (tester) async {
    await pumpRealApp(tester, platformBrightness: Brightness.light);
    final context = tester.element(find.byType(LoginPage));
    final theme = Theme.of(context);
    final expected = AppTheme.light();
    expect(theme.brightness, Brightness.light);
    expect(theme.colorScheme.primary, expected.colorScheme.primary);
    expect(theme.scaffoldBackgroundColor, expected.scaffoldBackgroundColor);
    expect(theme.textTheme.bodyMedium?.fontFamily, expected.textTheme.bodyMedium?.fontFamily);
    expect(theme.colorScheme.primary, isNot(ThemeData().colorScheme.primary));
  });

  testWidgets('the dark theme is used when the phone is in dark mode', (tester) async {
    await pumpRealApp(tester, platformBrightness: Brightness.dark);
    final theme = Theme.of(tester.element(find.byType(LoginPage)));
    expect(theme.brightness, Brightness.dark);
    expect(theme.scaffoldBackgroundColor, AppTheme.dark().scaffoldBackgroundColor);
  });

  testWidgets('MaterialLocalizations and text direction are available under every screen', (tester) async {
    await pumpRealApp(tester);
    final context = tester.element(find.byType(LoginPage));
    // These throw when a delegate is missing (for example after a mix of
    // package:flutter/material.dart and package:material_ui).
    final l10n = MaterialLocalizations.of(context);
    expect(l10n.okButtonLabel, 'OK');
    expect(l10n.cancelButtonLabel, 'Cancel');
    expect(l10n.backButtonTooltip, 'Back');
    expect(Directionality.of(context), TextDirection.ltr);
    expect(Localizations.localeOf(context).languageCode, 'en');
  });

  testWidgets('dialogs, date pickers and snack bars open under the real app', (tester) async {
    await pumpRealApp(tester);
    final context = tester.element(find.byType(LoginPage));

    showDialog<void>(context: context, builder: (_) => const AlertDialog(content: Text('dialog body')));
    await tester.pumpAndSettle();
    expect(find.text('dialog body'), findsOneWidget);
    Navigator.of(context, rootNavigator: true).pop();
    await tester.pumpAndSettle();

    showDatePicker(
      context: context,
      initialDate: DateTime(2030, 1, 15),
      firstDate: DateTime(2030),
      lastDate: DateTime(2031),
    );
    await tester.pumpAndSettle();
    expect(find.text('OK'), findsOneWidget);
    expect(find.text('Cancel'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('snack text')));
    await tester.pump();
    expect(find.text('snack text'), findsOneWidget);
  });
}
