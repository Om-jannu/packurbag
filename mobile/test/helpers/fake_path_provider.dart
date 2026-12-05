import 'dart:io';

import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

/// Points path_provider's documents and temp folders at fresh temp
/// directories, so file-based repositories run against a real disk.
class FakePathProvider extends PathProviderPlatform with MockPlatformInterfaceMixin {
  FakePathProvider()
      : root = Directory.systemTemp.createTempSync('pkb_test_') {
    documents.createSync();
    temporary.createSync();
  }

  final Directory root;
  Directory get documents => Directory('${root.path}/documents');
  Directory get temporary => Directory('${root.path}/temp');

  @override
  Future<String?> getApplicationDocumentsPath() async => documents.path;

  @override
  Future<String?> getTemporaryPath() async => temporary.path;

  void dispose() {
    if (root.existsSync()) root.deleteSync(recursive: true);
  }
}

/// Installs a [FakePathProvider] for one test and returns it.
FakePathProvider installFakePathProvider() {
  final fake = FakePathProvider();
  PathProviderPlatform.instance = fake;
  return fake;
}
