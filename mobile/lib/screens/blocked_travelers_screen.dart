import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../components/global_snackbar.dart';
import '../data/app_exception.dart';
import '../models/blocked_traveler.dart';
import '../providers/auth_provider.dart';
import '../providers/discovery_providers.dart';
import '../providers/repository_providers.dart';
import '../theme/app_theme.dart';
import '../widgets/empty_state.dart';
import '../widgets/list_row_shimmer.dart';
import '../widgets/sub_screen_header.dart';

/// Profile → Blocked travelers: everyone the user blocked from a chat, with
/// a way to unblock them.
class BlockedTravelersScreen extends ConsumerWidget {
  const BlockedTravelersScreen({super.key});

  Future<void> _unblock(BuildContext context, WidgetRef ref, BlockedTraveler traveler) async {
    try {
      await ref.read(safetyRepositoryProvider).unblock(traveler.userId);
      ref.invalidate(blockedTravelersProvider);
      // They can show up in Nearby again.
      final userId = ref.read(authProvider).value?.id;
      if (userId != null) ref.invalidate(nearbyTravelersProvider(userId));
      if (context.mounted) {
        GlobalSnackbar.show(context, '${traveler.username} unblocked', success: true);
      }
    } on AppException catch (error) {
      if (context.mounted) GlobalSnackbar.show(context, error.message);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final blocked = ref.watch(blockedTravelersProvider);
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            const SubScreenHeader(title: 'Blocked travelers'),
            Expanded(
              child: blocked.when(
                loading: () => const ListRowShimmerList(),
                error: (error, _) => Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          error is AppException ? error.message : '$error',
                          textAlign: TextAlign.center,
                          style: AppTextStyles.body(color: AppTheme.textPrimary(context)),
                        ),
                        const SizedBox(height: 12),
                        TextButton(
                          onPressed: () => ref.invalidate(blockedTravelersProvider),
                          child: const Text('Try again'),
                        ),
                      ],
                    ),
                  ),
                ),
                data: (travelers) {
                  if (travelers.isEmpty) {
                    return const EmptyState(
                      icon: LucideIcons.userCheck,
                      title: 'No blocked travelers',
                      message: 'People you block from a chat show up here.',
                    );
                  }
                  return ListView.builder(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    itemCount: travelers.length,
                    itemBuilder: (context, index) {
                      final traveler = travelers[index];
                      return Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                        child: Row(
                          children: [
                            CircleAvatar(
                              radius: 20,
                              backgroundColor: AppTheme.borderMuted(context),
                              child: Text(
                                traveler.username.isEmpty
                                    ? '?'
                                    : traveler.username[0].toUpperCase(),
                                style: AppTextStyles.bodyBold(color: AppTheme.textPrimary(context)),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                traveler.username,
                                style: AppTextStyles.bodyBold(color: AppTheme.textPrimary(context)),
                              ),
                            ),
                            TextButton(
                              onPressed: () => _unblock(context, ref, traveler),
                              child: const Text('Unblock'),
                            ),
                          ],
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
