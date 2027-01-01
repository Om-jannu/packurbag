import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../models/shared_itinerary.dart';
import '../theme/app_theme.dart';

/// An itinerary received or sent in chat: title, destination, dates and the
/// number of activities, with a button to open it.
class ItineraryCardBubble extends StatelessWidget {
  const ItineraryCardBubble({
    super.key,
    required this.itinerary,
    required this.isMe,
    required this.onView,
  });

  final SharedItinerary itinerary;
  final bool isMe;
  final VoidCallback onView;

  String get _dates {
    final start = itinerary.startDate;
    final end = itinerary.endDate;
    final full = DateFormat('d MMM yyyy');
    if (start == end) return full.format(start);
    return '${DateFormat('d MMM').format(start)} – ${full.format(end)}';
  }

  @override
  Widget build(BuildContext context) {
    final count = itinerary.items.length;
    return Align(
      alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        padding: const EdgeInsets.all(14),
        constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.75),
        decoration: BoxDecoration(
          color: isMe
              ? AppTheme.accent(context).withValues(alpha: 0.15)
              : AppTheme.surfaceInput(context),
          borderRadius: BorderRadius.circular(18),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Icon(LucideIcons.mapPinned, size: 16, color: AppTheme.textMuted(context)),
                const SizedBox(width: 6),
                Text('Itinerary',
                    style: AppTextStyles.caption(color: AppTheme.textMuted(context))),
              ],
            ),
            const SizedBox(height: 6),
            Text(itinerary.title,
                style: AppTextStyles.bodyBold(color: AppTheme.textPrimary(context))),
            const SizedBox(height: 2),
            Text(
              '${itinerary.destination} · $_dates',
              style: AppTextStyles.caption(color: AppTheme.textMuted(context, opacity: 0.8)),
            ),
            const SizedBox(height: 2),
            Text(
              '$count ${count == 1 ? 'activity' : 'activities'}',
              style: AppTextStyles.caption(color: AppTheme.textMuted(context, opacity: 0.8)),
            ),
            const SizedBox(height: 8),
            OutlinedButton(onPressed: onView, child: const Text('View')),
          ],
        ),
      ),
    );
  }
}
