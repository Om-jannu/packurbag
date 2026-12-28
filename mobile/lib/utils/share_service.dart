import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// Opens Android's share sheet. Behind a class so tests can replace it.
class ShareService {
  const ShareService();

  Future<void> shareText(String text, {String? subject}) async {
    await SharePlus.instance.share(ShareParams(text: text, subject: subject));
  }

  /// Writes [content] to a temporary file called [fileName], shares it, and
  /// deletes it afterwards.
  Future<void> shareFile({
    required String fileName,
    required String content,
    required String mimeType,
    String? text,
  }) async {
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/$fileName');
    await file.writeAsString(content);
    try {
      await SharePlus.instance.share(
        ShareParams(files: [XFile(file.path, mimeType: mimeType)], text: text),
      );
    } finally {
      if (await file.exists()) await file.delete();
    }
  }

  /// Like [shareFile], for binary content such as a PDF.
  Future<void> shareBytes({
    required String fileName,
    required Uint8List bytes,
    required String mimeType,
  }) async {
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/$fileName');
    await file.writeAsBytes(bytes, flush: true);
    try {
      await SharePlus.instance.share(
        ShareParams(files: [XFile(file.path, mimeType: mimeType)]),
      );
    } finally {
      if (await file.exists()) await file.delete();
    }
  }
}
