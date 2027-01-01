import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:packurbag/components/action_snack_bar.dart';

void main() {
  Future<ScaffoldMessengerState> pumpApp(WidgetTester tester) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: SizedBox())));
    return ScaffoldMessenger.of(tester.element(find.byType(Scaffold)));
  }

  testWidgets('has a normal duration, is not persistent and can be swiped', (tester) async {
    final messenger = await pumpApp(tester);
    showActionSnackBar(messenger, message: 'Done', actionLabel: 'Undo', onAction: () {});
    await tester.pump();
    final bar = tester.widget<SnackBar>(find.byType(SnackBar));
    expect(bar.persist, isFalse);
    expect(bar.duration, actionSnackBarDuration);
    expect(actionSnackBarDuration, const Duration(seconds: 6));
    expect(bar.dismissDirection, DismissDirection.horizontal);
  });

  testWidgets('goes away on its own', (tester) async {
    final messenger = await pumpApp(tester);
    showActionSnackBar(messenger, message: 'Done', actionLabel: 'Undo', onAction: () {});
    await tester.pumpAndSettle(const Duration(seconds: 1));
    expect(find.text('Done'), findsOneWidget);
    await tester.pump(const Duration(seconds: 7));
    await tester.pumpAndSettle();
    expect(find.text('Done'), findsNothing);
  });

  testWidgets('a second bar replaces the first and the action runs once', (tester) async {
    final messenger = await pumpApp(tester);
    var pressed = 0;
    showActionSnackBar(messenger, message: 'First', actionLabel: 'A', onAction: () {});
    await tester.pump();
    showActionSnackBar(messenger, message: 'Second', actionLabel: 'Undo', onAction: () => pressed++);
    await tester.pumpAndSettle(const Duration(seconds: 1));
    expect(find.text('First'), findsNothing);
    expect(find.text('Second'), findsOneWidget);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(pressed, 1);
    expect(find.text('Second'), findsNothing);
  });

  test('no snackbar with an action is built outside showActionSnackBar', () {
    // Flutter keeps a SnackBar that has an action on screen until it is tapped
    // unless persist is false. New action bars must go through the helper.
    final offenders = <String>[];
    for (final entity in Directory('lib').listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      if (entity.path.endsWith('components/action_snack_bar.dart')) continue;
      if (entity.readAsStringSync().contains('SnackBarAction(')) offenders.add(entity.path);
    }
    expect(offenders, isEmpty);
  });
}
