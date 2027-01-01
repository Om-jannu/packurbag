import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../data/phrasebook.dart';
import '../services/phrase_speaker.dart';
import '../theme/app_theme.dart';
import '../widgets/sub_screen_header.dart';

/// Common travel phrases in a few languages. The words are bundled with the
/// app, so they show with no connection; speaking needs a voice installed on
/// the phone.
class PhrasebookScreen extends ConsumerStatefulWidget {
  const PhrasebookScreen({super.key});

  @override
  ConsumerState<PhrasebookScreen> createState() => _PhrasebookScreenState();
}

class _PhrasebookScreenState extends ConsumerState<PhrasebookScreen> {
  PhrasebookLanguage _language = phrasebookLanguages.first;
  String _query = '';

  Future<void> _speak(Phrase phrase) async {
    final result = await ref.read(phraseSpeakerProvider).speak(phrase.text, _language.code);
    if (!mounted || result == SpeakResult.spoken) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text("Voice for ${_language.name} isn't available on this device.")),
    );
  }

  @override
  Widget build(BuildContext context) {
    final query = _query.trim().toLowerCase();
    final phrases = [
      for (final phrase in phrasesFor(_language.code))
        if (query.isEmpty || phrase.english.toLowerCase().contains(query)) phrase,
    ];
    final muted = AppTextStyles.caption(color: AppTheme.textMuted(context));
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            const SubScreenHeader(title: 'Phrasebook'),
            SizedBox(
              height: 52,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                children: [
                  for (final language in phrasebookLanguages)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        key: Key('lang_${language.code}'),
                        label: Text(language.name),
                        selected: language.code == _language.code,
                        onSelected: (_) => setState(() => _language = language),
                      ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: TextField(
                key: const Key('phraseSearch'),
                onChanged: (value) => setState(() => _query = value),
                decoration: InputDecoration(
                  hintText: 'Search in English',
                  prefixIcon: Icon(LucideIcons.search, color: AppTheme.textMuted(context)),
                ),
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                children: [
                  Text(
                    'Works offline. Speaking needs a ${_language.name} voice installed on this phone.',
                    key: const Key('phrasebookOffline'),
                    style: muted,
                  ),
                  const SizedBox(height: 12),
                  if (phrases.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 24),
                      child: Text(
                        'No phrases match.',
                        key: const Key('noPhrases'),
                        textAlign: TextAlign.center,
                        style: muted,
                      ),
                    ),
                  for (final category in PhraseCategory.values)
                    ..._section(context, category, [
                      for (final p in phrases)
                        if (p.category == category) p,
                    ]),
                  const SizedBox(height: 8),
                  Text(
                    phrasebookFooter,
                    key: const Key('phrasebookFooter'),
                    style: muted,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _section(BuildContext context, PhraseCategory category, List<Phrase> phrases) {
    if (phrases.isEmpty) return const [];
    return [
      Padding(
        padding: const EdgeInsets.only(top: 8, bottom: 6),
        child: Text(
          category.label.toUpperCase(),
          style: AppTextStyles.tag(color: AppTheme.textMuted(context, opacity: 0.4)),
        ),
      ),
      Container(
        decoration: AppTheme.flatCard(context),
        child: Column(
          children: [
            for (var i = 0; i < phrases.length; i++) ...[
              if (i > 0) Divider(height: 1, color: AppTheme.borderMuted(context)),
              _PhraseRow(phrase: phrases[i], onSpeak: () => _speak(phrases[i])),
            ],
          ],
        ),
      ),
    ];
  }
}

class _PhraseRow extends StatelessWidget {
  const _PhraseRow({required this.phrase, required this.onSpeak});

  final Phrase phrase;
  final VoidCallback onSpeak;

  @override
  Widget build(BuildContext context) {
    final muted = AppTextStyles.caption(color: AppTheme.textMuted(context));
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 8, 4, 8),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(phrase.english, style: muted),
                const SizedBox(height: 2),
                Text(
                  phrase.text,
                  style: AppTextStyles.bodyBold(color: AppTheme.textPrimary(context)),
                ),
                if (phrase.romanized case final reading?) Text(reading, style: muted),
                if (phrase.note case final note?) Text(note, style: muted),
              ],
            ),
          ),
          IconButton(
            key: Key('speak_${phrase.id}'),
            tooltip: 'Speak',
            onPressed: onSpeak,
            icon: Icon(LucideIcons.volume2, color: AppTheme.accent(context)),
          ),
        ],
      ),
    );
  }
}
