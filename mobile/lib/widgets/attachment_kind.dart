import 'package:flutter/material.dart';
import 'package:open_filex/open_filex.dart';
import 'package:share_plus/share_plus.dart';

import '../data/local_vault.dart';

const _imageExtensions = {'jpg', 'jpeg', 'png', 'gif', 'webp', 'bmp', 'heic', 'heif'};

/// Lower-case extension of the file a stored attachment was picked as:
/// `…/1712_passport.pdf.enc` → `pdf`. Empty when there is none.
String attachmentExtension(String path) {
  var name = path.split('/').last;
  if (name.endsWith('.enc')) name = name.substring(0, name.length - 4);
  final dot = name.lastIndexOf('.');
  if (dot <= 0 || dot == name.length - 1) return '';
  return name.substring(dot + 1).toLowerCase();
}

/// `1712_passport.pdf.enc` → `passport.pdf`.
String attachmentDisplayName(String path) {
  var name = path.split('/').last;
  if (name.endsWith('.enc')) name = name.substring(0, name.length - 4);
  return name.replaceFirst(RegExp(r'^\d+_'), '');
}

bool isImageAttachment(String path) {
  final ext = attachmentExtension(path);
  // A name without an extension is tried as an image, as before.
  return ext.isEmpty || _imageExtensions.contains(ext);
}

bool isPdfAttachment(String path) => attachmentExtension(path) == 'pdf';

/// Opens [path] in whichever installed app handles that file type. The stored
/// file is encrypted, so the other app gets a temporary decrypted copy that is
/// deleted a few minutes later. Falls back to the share sheet when no app can
/// open it.
Future<void> openAttachmentExternally(BuildContext context, String path) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    await LocalVault().withDecryptedCopies([path], (files) async {
      final result = await OpenFilex.open(files.first.path);
      if (result.type == ResultType.done) return;
      messenger.showSnackBar(
        SnackBar(
          content: const Text('No app on this phone can open this file.'),
          action: SnackBarAction(
            label: 'Share',
            onPressed: () => LocalVault().withDecryptedCopies(
              [path],
              (copies) => SharePlus.instance.share(ShareParams(files: copies)),
            ),
          ),
        ),
      );
    });
  } catch (_) {
    messenger.showSnackBar(
      const SnackBar(content: Text("Couldn't open this file.")),
    );
  }
}
