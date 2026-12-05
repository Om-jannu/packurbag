import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:packurbag/widgets/attachment_thumbnail.dart';

void main() {
  group('thumbnailCacheWidth', () {
    test('is twice the longest side in physical pixels', () {
      expect(thumbnailCacheWidth(BoxConstraints.tight(const Size(100, 100)), 3), 600);
    });

    test('uses the finite side when the other is unbounded', () {
      expect(thumbnailCacheWidth(const BoxConstraints(maxWidth: 120), 3), 720);
    });

    test('is null, so the photo decodes at full size, when nothing is bounded', () {
      expect(thumbnailCacheWidth(const BoxConstraints(), 3), isNull);
    });

    test('is null for a zero-size box', () {
      expect(thumbnailCacheWidth(BoxConstraints.tight(Size.zero), 3), isNull);
    });
  });
}
