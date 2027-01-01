import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../data/update_checker.dart';
import '../providers/update_providers.dart';
import '../theme/app_theme.dart';
import 'update_install_button.dart';

/// Opens the offer's download link, with a short message if it cannot open.
Future<void> downloadUpdate(
  BuildContext context,
  WidgetRef ref,
  UpdateOffer offer,
) async {
  final messenger = ScaffoldMessenger.of(context);
  final opened = await ref.read(updateControllerProvider.notifier).download(offer);
  if (!opened) {
    messenger.showSnackBar(
      const SnackBar(content: Text("Couldn't open the download link.")),
    );
  }
}

/// What's new for [offer]: the release notes as plain text, plus Download.
/// The notes come from GitHub, so they are only ever shown as text.
Future<void> showUpdateSheet(
  BuildContext context,
  WidgetRef ref,
  UpdateOffer offer,
) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheetContext) => SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(sheetContext).size.height * 0.7,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                "What's new in ${offer.release.version}",
                style: AppTextStyles.sectionTitle(
                  color: AppTheme.textPrimary(sheetContext),
                ),
              ),
              const SizedBox(height: 12),
              Flexible(
                child: SingleChildScrollView(
                  child: Text(
                    offer.release.notes.isEmpty
                        ? 'No release notes were published for this version.'
                        : offer.release.notes,
                    style: AppTextStyles.body(
                      color: AppTheme.textPrimary(sheetContext),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              if (offer.apkAsset != null) ...[
                UpdateInstallButton(offer: offer),
                const SizedBox(height: 8),
                OutlinedButton(
                  onPressed: () => downloadUpdate(sheetContext, ref, offer),
                  child: const Text('Download'),
                ),
              ] else
                FilledButton(
                  onPressed: () => downloadUpdate(sheetContext, ref, offer),
                  child: const Text('Download'),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// A dismissible strip above the navigation bar when a newer version exists.
class UpdateBanner extends ConsumerWidget {
  const UpdateBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final offer = ref.watch(updateControllerProvider);
    if (offer == null) return const SizedBox.shrink();
    final controller = ref.read(updateControllerProvider.notifier);
    final color = AppTheme.textPrimary(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      color: AppTheme.surfaceInput(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(LucideIcons.download, size: 16, color: AppTheme.accent(context)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Update available: ${offer.release.version}',
                  style: AppTextStyles.label(color: color, weight: FontWeight.w700),
                ),
              ),
            ],
          ),
          if (offer.apkAsset != null) UpdateInstallButton(offer: offer),
          Wrap(
            spacing: 4,
            children: [
              TextButton(
                onPressed: () => downloadUpdate(context, ref, offer),
                child: const Text('Download'),
              ),
              TextButton(
                onPressed: () => showUpdateSheet(context, ref, offer),
                child: const Text("What's new"),
              ),
              TextButton(onPressed: controller.later, child: const Text('Later')),
              TextButton(
                onPressed: () => controller.skip(offer),
                child: const Text('Skip this version'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
