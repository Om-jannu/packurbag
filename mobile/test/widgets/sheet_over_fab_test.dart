import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:packurbag/components/sheet_messenger.dart';

void main() {
  // MainScreen's Scaffold owns the floating button and the tab pages live in
  // a nested Navigator inside its body, which is what this reproduces.
  testWidgets('a form sheet opened from a tab is drawn over the floating button',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          floatingActionButton: FloatingActionButton(
            onPressed: () {},
            child: const Icon(Icons.add),
          ),
          body: Navigator(
            onGenerateRoute: (_) => MaterialPageRoute<void>(
              builder: (context) => Center(
                child: TextButton(
                  onPressed: () => showFormSheet<void>(
                    context,
                    builder: (_) => const SizedBox(
                      height: 600,
                      child: Align(
                        alignment: Alignment.bottomRight,
                        child: Text('Create trip'),
                      ),
                    ),
                  ),
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    expect(find.byType(FloatingActionButton).hitTestable(), findsOneWidget);

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    expect(find.text('Create trip'), findsOneWidget);
    expect(find.byType(FloatingActionButton).hitTestable(), findsNothing);
  });
}
