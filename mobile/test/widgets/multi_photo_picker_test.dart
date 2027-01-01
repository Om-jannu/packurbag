import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:packurbag/theme/app_theme.dart';
import 'package:packurbag/widgets/multi_photo_picker.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

/// Records what the picker asked the platform for, and picks nothing.
class FakeImagePicker extends ImagePickerPlatform with MockPlatformInterfaceMixin {
  ImageOptions? galleryOptions;
  ImagePickerOptions? cameraOptions;

  @override
  Future<List<XFile>> getMultiImageWithOptions({
    MultiImagePickerOptions options = const MultiImagePickerOptions(),
  }) async {
    galleryOptions = options.imageOptions;
    return [];
  }

  @override
  Future<XFile?> getImageFromSource({
    required ImageSource source,
    ImagePickerOptions options = const ImagePickerOptions(),
  }) async {
    cameraOptions = options;
    return null;
  }
}

void main() {
  late FakeImagePicker picker;

  setUp(() {
    picker = FakeImagePicker();
    ImagePickerPlatform.instance = picker;
  });

  Future<void> openAddMenu(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: MultiPhotoPicker(
            existingPhotoPaths: const [],
            newPhotos: const [],
            onRemoveExisting: (_) {},
            onRemoveNew: (_) {},
            onPhotosPicked: (_) {},
          ),
        ),
      ),
    );
    await tester.tap(find.byIcon(LucideIcons.plus));
    await tester.pumpAndSettle();
  }

  testWidgets('gallery photos are scaled down to 2048 pixels', (tester) async {
    await openAddMenu(tester);
    await tester.tap(find.text('Choose from gallery'));
    await tester.pumpAndSettle();
    expect(picker.galleryOptions?.maxWidth, 2048);
    expect(picker.galleryOptions?.maxHeight, 2048);
    expect(picker.galleryOptions?.imageQuality, 85);
  });

  testWidgets('camera photos are scaled down to 2048 pixels', (tester) async {
    await openAddMenu(tester);
    await tester.tap(find.text('Take photo'));
    await tester.pumpAndSettle();
    expect(picker.cameraOptions?.maxWidth, 2048);
    expect(picker.cameraOptions?.maxHeight, 2048);
    expect(picker.cameraOptions?.imageQuality, 85);
  });
}
