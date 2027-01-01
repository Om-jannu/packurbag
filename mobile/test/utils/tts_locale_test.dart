import 'package:flutter_test/flutter_test.dart';
import 'package:packurbag/utils/tts_locale.dart';

void main() {
  test('an exact tag wins, ignoring case', () {
    expect(resolveTtsLocale('fr', ['en-US', 'fr', 'fr-FR']), 'fr');
    expect(resolveTtsLocale('FR', ['fr']), 'fr');
  });

  test('a regional variant matches with a dash or an underscore', () {
    expect(resolveTtsLocale('fr', ['en-US', 'fr-FR']), 'fr-FR');
    expect(resolveTtsLocale('pt', ['pt_BR']), 'pt_BR');
  });

  test('no match returns null, and a longer code is not a prefix match', () {
    expect(resolveTtsLocale('ja', ['en-US', 'fr-FR']), isNull);
    expect(resolveTtsLocale('fr', ['fra-FR', 'fil-PH']), isNull);
    expect(resolveTtsLocale('fr', const []), isNull);
  });
}
