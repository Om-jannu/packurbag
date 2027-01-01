import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../providers/repository_providers.dart';
import '../theme/app_theme.dart';

/// Text shown while a request is unusually slow.
const serverWakingMessage =
    'Waking up the server… free hosting can take up to a minute';

/// A thin strip shown while any request has been waiting a few seconds
/// (see [ApiClient.serverSlow]). The server runs on Render's free plan,
/// which sleeps when idle, so the first request after a while can take up
/// to a minute. Without this, that wait looked like the app had hung.
class ServerWakingBanner extends ConsumerWidget {
  const ServerWakingBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ValueListenableBuilder<bool>(
      valueListenable: ref.watch(apiClientProvider).serverSlow,
      builder: (context, slow, _) {
        if (!slow) return const SizedBox.shrink();
        final color = AppTheme.textPrimary(context);
        return Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          color: AppTheme.surfaceInput(context),
          child: Row(
            children: [
              Icon(LucideIcons.hourglass, size: 16, color: AppTheme.accent(context)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  serverWakingMessage,
                  style: AppTextStyles.caption(color: color),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
