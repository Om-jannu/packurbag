import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

/// Reads the text in a photo. It runs on the phone with the Latin model that
/// ships inside the app, so the picture and the text never leave the phone.
/// Behind a class so tests can replace it (ML Kit itself needs a device).
abstract class TextRecognizerService {
  /// The recognised text, one entry per line of text in the picture. Empty
  /// when nothing is found or the platform has no recognizer. Throws if the
  /// image cannot be read.
  Future<List<String>> recognizeLines(String imagePath);
}

class MlKitTextRecognizerService implements TextRecognizerService {
  const MlKitTextRecognizerService();

  static bool get _supported => !kIsWeb && Platform.isAndroid;

  @override
  Future<List<String>> recognizeLines(String imagePath) async {
    if (!_supported) return const [];
    final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
    try {
      final result = await recognizer.processImage(InputImage.fromFilePath(imagePath));
      return [
        for (final block in result.blocks)
          for (final line in block.lines) line.text,
      ];
    } finally {
      await recognizer.close();
    }
  }
}
