import 'package:flutter_riverpod/flutter_riverpod.dart';

/// True when the startup check found secure storage data that was lost or
/// cannot be read after an update. Overridden in main() with the real result.
final secureStorageDataLossProvider = Provider<bool>((ref) => false);
