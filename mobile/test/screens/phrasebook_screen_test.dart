import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:packurbag/screens/phrasebook_screen.dart';
import 'package:packurbag/services/phrase_speaker.dart';
import 'package:packurbag/theme/app_theme.dart';

class _FakeSpeaker implements PhraseSpeaker {
  final spoken = <(String, String)>[];
  SpeakResult result = SpeakResult.spoken;

  @override
  Future<SpeakResult> speak(String text, String languageCode) async {
    spoken.add((text, languageCode));
    return result;
  }
}

void main() {
  late _FakeSpeaker speaker;

  Future<void> open(WidgetTester tester) async {
    speaker = _FakeSpeaker();
    tester.view.physicalSize = const Size(800, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [phraseSpeakerProvider.overrideWithValue(speaker)],
        child: MaterialApp(theme: AppTheme.light(), home: const PhrasebookScreen()),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('opens on French with the categories and the footer', (tester) async {
    await open(tester);
    expect(find.text('Bonjour'), findsOneWidget);
    expect(find.text('GREETINGS'), findsOneWidget);
    expect(find.text('HEALTH'), findsOneWidget);
    expect(find.byKey(const Key('phrasebookFooter')), findsOneWidget);
    expect(find.textContaining('Works offline'), findsOneWidget);
  });

  testWidgets('switching language shows that language, with its romanisation', (tester) async {
    await open(tester);
    await tester.scrollUntilVisible(
      find.byKey(const Key('lang_ja')),
      100,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.byKey(const Key('lang_ja')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('lang_ja')));
    await tester.pumpAndSettle();
    expect(find.text('こんにちは'), findsOneWidget);
    expect(find.text('Konnichiwa'), findsOneWidget);
    expect(find.text('Bonjour'), findsNothing);
  });

  testWidgets('search filters by English text and shows an empty message', (tester) async {
    await open(tester);
    await tester.enterText(find.byKey(const Key('phraseSearch')), 'hospital');
    await tester.pumpAndSettle();
    expect(find.text('Où est l\'hôpital ?'), findsOneWidget);
    expect(find.text('Bonjour'), findsNothing);
    await tester.enterText(find.byKey(const Key('phraseSearch')), 'zzzz');
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('noPhrases')), findsOneWidget);
  });

  testWidgets('the speaker button speaks the foreign text in the chosen language', (tester) async {
    await open(tester);
    await tester.tap(find.byKey(const Key('lang_de')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('speak_thank_you')));
    await tester.pumpAndSettle();
    expect(speaker.spoken, [('Danke', 'de')]);
  });

  testWidgets('a missing voice shows the same message the translator uses', (tester) async {
    await open(tester);
    speaker.result = SpeakResult.voiceMissing;
    await tester.tap(find.byKey(const Key('speak_hello')));
    await tester.pumpAndSettle();
    expect(find.text("Voice for French isn't available on this device."), findsOneWidget);
  });
}
