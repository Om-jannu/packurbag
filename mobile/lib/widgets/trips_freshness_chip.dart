import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../data/app_exception.dart';
import '../providers/trip_providers.dart';
import '../theme/app_theme.dart';
import '../utils.dart';

/// The note shown while the trips on screen are the copy saved on the
/// phone, or after a refresh failed (say the one after adding a trip), since
/// the list may then be missing changes. Null once the server has confirmed
/// the list.
String? tripsFreshnessLabel(TripsFreshness freshness, DateTime now) {
  final failure = freshness.refreshFailure;
  if (!freshness.fromCache && failure == null) return null;
  final updated = freshness.lastUpdated;
  final since = updated == null ? '' : ' · last updated ${timeAgo(updated, now)}';
  if (freshness.refreshing) return 'Updating…$since';
  if (failure == null) return null;
  if (failure == AppErrorKind.offline) return 'Offline$since';
  return "Couldn't refresh$since";
}

/// A thin strip saying the trips shown may not be the latest (the saved
/// copy, or a refresh failed) and how old they are, so nobody mistakes an
/// offline list for the latest one. Tap to retry.
class TripsFreshnessChip extends ConsumerWidget {
  const TripsFreshnessChip({super.key, required this.userId});

  final String userId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final freshness = ref.watch(tripsFreshnessProvider(userId));
    final label = tripsFreshnessLabel(freshness, DateTime.now());
    if (label == null) return const SizedBox.shrink();
    final failed = freshness.refreshFailure != null && !freshness.refreshing;
    final color = AppTheme.textPrimary(context);
    return InkWell(
      onTap: freshness.refreshing
          ? null
          : () => ref.read(tripsProvider(userId).notifier).refresh(),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        color: AppTheme.surfaceInput(context),
        child: Row(
          children: [
            Icon(
              failed ? LucideIcons.cloudOff : LucideIcons.refreshCw,
              size: 14,
              color: AppTheme.accent(context),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(label, style: AppTextStyles.caption(color: color)),
            ),
          ],
        ),
      ),
    );
  }
}
