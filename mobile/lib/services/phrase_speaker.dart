import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tts/flutter_tts.dart';

import '../utils/tts_locale.dart';

enum SpeakResult { spoken, voiceMissing }

/// Speaks a phrase with the phone's text-to-speech engine. The text is static
/// and bundled; only the voice must be installed on the phone.
abstract class PhraseSpeaker {
  Future<SpeakResult> speak(String text, String languageCode);
}

class FlutterTtsPhraseSpeaker implements PhraseSpeaker {
  FlutterTtsPhraseSpeaker([FlutterTts? tts]) : _tts = tts ?? FlutterTts();

  final FlutterTts _tts;
  List<String> _voices = const [];

  /// The voice list can be empty if asked too early (the engine binds
  /// asynchronously), so it is asked again a few times, as the translator does.
  Future<List<String>> _fetchVoices() async {
    for (var attempt = 0; attempt < 3; attempt++) {
      try {
        final languages = await _tts.getLanguages;
        final voices = List<String>.from(languages as List);
        if (voices.isNotEmpty) return voices;
      } on Object {
        // Retry below.
      }
      if (attempt < 2) await Future<void>.delayed(const Duration(milliseconds: 300));
    }
    return const [];
  }

  @override
  Future<SpeakResult> speak(String text, String languageCode) async {
    if (_voices.isEmpty) _voices = await _fetchVoices();
    final locale = resolveTtsLocale(languageCode, _voices);
    if (locale == null) return SpeakResult.voiceMissing;
    try {
      final result = await _tts.setLanguage(locale);
      if (result != 1) return SpeakResult.voiceMissing;
      await _tts.setSpeechRate(0.5);
      await _tts.setPitch(1.0);
      await _tts.speak(text);
      return SpeakResult.spoken;
    } on Object {
      return SpeakResult.voiceMissing;
    }
  }
}

final phraseSpeakerProvider = Provider<PhraseSpeaker>((ref) => FlutterTtsPhraseSpeaker());
