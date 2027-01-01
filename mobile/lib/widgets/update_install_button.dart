import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../data/update_checker.dart';
import '../providers/update_providers.dart';

/// "Install" for an update: downloads the APK into the app's private cache,
/// checks it and hands it to Android, which asks the user to confirm. Shows
/// nothing when the release has no APK for this phone. The browser Download
/// button next to it stays as the fallback.
class UpdateInstallButton extends ConsumerWidget {
  const UpdateInstallButton({super.key, required this.offer});

  final UpdateOffer offer;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (offer.apkAsset == null) return const SizedBox.shrink();
    final state = ref.watch(apkInstallControllerProvider);
    final controller = ref.read(apkInstallControllerProvider.notifier);

    ref.listen(apkInstallControllerProvider, (previous, next) {
      if (previous?.phase == next.phase) return;
      if (next.phase == ApkInstallPhase.failed && next.message != null) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(next.message!)));
      } else if (next.phase == ApkInstallPhase.needsPermission) {
        _askForPermission(context, controller);
      }
    });

    switch (state.phase) {
      case ApkInstallPhase.downloading:
        return Row(
          children: [
            Expanded(
              child: LinearProgressIndicator(
                key: const Key('installProgress'),
                value: state.progress > 0 ? state.progress : null,
              ),
            ),
            TextButton(onPressed: controller.cancel, child: const Text('Cancel')),
          ],
        );
      case ApkInstallPhase.verifying:
        return const _Waiting('Checking the file…');
      case ApkInstallPhase.installing:
        return const _Waiting('Waiting for Android…');
      case ApkInstallPhase.done:
        return const _Waiting('Installed. Packurbag will restart.');
      case ApkInstallPhase.idle:
      case ApkInstallPhase.needsPermission:
      case ApkInstallPhase.failed:
        return FilledButton(
          onPressed: () => controller.start(offer),
          child: const Text('Install'),
        );
    }
  }

  Future<void> _askForPermission(BuildContext context, ApkInstallController controller) async {
    final open = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Allow installing updates'),
        content: const Text(
          'To install updates, allow Packurbag under Install unknown apps. You only do this once.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Not now'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Open settings'),
          ),
        ],
      ),
    );
    if (open == true) {
      await controller.openInstallSettings();
    } else {
      controller.reset();
    }
  }
}

class _Waiting extends StatelessWidget {
  const _Waiting(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
        const SizedBox(width: 12),
        Expanded(child: Text(text)),
      ],
    );
  }
}
