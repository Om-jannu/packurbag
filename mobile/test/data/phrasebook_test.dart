import 'package:flutter_test/flutter_test.dart';
import 'package:packurbag/data/phrasebook.dart';

void main() {
  final ids = [for (final d in phraseDefs) d.id];

  test('phrase ids are unique and every category has phrases', () {
    expect(ids.toSet().length, ids.length);
    for (final category in PhraseCategory.values) {
      expect(phraseDefs.where((d) => d.category == category), isNotEmpty, reason: category.name);
    }
  });

  test('the five categories the app promises exist', () {
    expect(
      [for (final c in PhraseCategory.values) c.label],
      ['Greetings', 'Getting around', 'Food and drink', 'Emergencies', 'Health'],
    );
  });

  test('every language has exactly the same phrase ids', () {
    for (final language in phrasebookLanguages) {
      final texts = phrasebookTexts[language.code];
      expect(texts, isNotNull, reason: language.code);
      expect(texts!.keys.toSet(), ids.toSet(), reason: language.code);
    }
    expect(phrasebookTexts.keys.toSet(), {for (final l in phrasebookLanguages) l.code});
  });

  test('no phrase text is empty and none has stray spaces at the edges', () {
    for (final entry in phrasebookTexts.entries) {
      for (final phrase in entry.value.entries) {
        final text = phrase.value.text;
        expect(text.trim(), isNotEmpty, reason: '${entry.key}/${phrase.key}');
        expect(text, text.trim(), reason: '${entry.key}/${phrase.key}');
      }
    }
    for (final def in phraseDefs) {
      expect(def.english.trim(), isNotEmpty);
    }
  });

  test('Hindi and Japanese carry a Latin reading, the Latin-script languages do not need one', () {
    for (final language in phrasebookLanguages) {
      final phrases = phrasesFor(language.code);
      for (final p in phrases) {
        if (language.needsRomanization) {
          expect(p.romanized, isNotNull, reason: '${language.code}/${p.id}');
          expect(RegExp(r'^[\x20-\x7E]+$').hasMatch(p.romanized!), isTrue, reason: '${language.code}/${p.id}');
        } else {
          expect(p.romanized, isNull, reason: '${language.code}/${p.id}');
        }
      }
    }
    expect(phrasebookLanguages.where((l) => l.needsRomanization).map((l) => l.code), ['hi', 'ja']);
  });

  test('phrasesFor keeps display order and is empty for an unknown language', () {
    expect([for (final p in phrasesFor('fr')) p.id], ids);
    expect(phrasesFor('fr').first.text, 'Bonjour');
    expect(phrasesFor('xx'), isEmpty);
  });

  test('language codes are ones the translator already offers', () {
    // The translator list in translation_page.dart uses these codes.
    expect({for (final l in phrasebookLanguages) l.code}, {'fr', 'es', 'de', 'it', 'pt', 'tr', 'hi', 'ja'});
  });

  test('the footer tells the reader to check with a local', () {
    expect(phrasebookFooter, 'Check with a local if it matters.');
  });
}
