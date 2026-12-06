import 'package:flutter_test/flutter_test.dart';
import 'package:packurbag/widgets/attachment_kind.dart';

void main() {
  test('extension ignores .enc and is lower-case', () {
    expect(attachmentExtension('/a/1712_Passport.PDF.enc'), 'pdf');
    expect(attachmentExtension('/a/1712_photo.jpg'), 'jpg');
    expect(attachmentExtension('/a/1712_noext.enc'), '');
  });

  test('display name drops timestamp prefix and .enc', () {
    expect(attachmentDisplayName('/a/1712_passport.pdf.enc'), 'passport.pdf');
  });

  test('kinds', () {
    expect(isPdfAttachment('/a/1_x.pdf.enc'), isTrue);
    expect(isImageAttachment('/a/1_x.heic.enc'), isTrue);
    expect(isImageAttachment('/a/1_x.docx.enc'), isFalse);
    expect(isImageAttachment('/a/1_x.enc'), isTrue);
  });
}
