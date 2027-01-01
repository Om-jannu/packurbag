import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../models/split_request.dart';
import '../models/split_request_card.dart';
import '../theme/app_theme.dart';
import '../utils/split_request_text.dart';
import 'split_request_actions.dart';

/// A payment request in a chat. [card] is the snapshot in the message;
/// [request] is the live state from the server (null until it loads).
/// A [removed] request has been deleted after its retention period.
class SplitRequestCardBubble extends StatelessWidget {
  const SplitRequestCardBubble({
    super.key,
    required this.card,
    required this.request,
    required this.isMe,
    required this.userId,
    this.removed = false,
    this.onChanged,
  });

  final SplitRequestCard card;
  final SplitRequest? request;
  final bool isMe;
  final String? userId;
  final bool removed;
  final ValueChanged<SplitRequest>? onChanged;

  @override
  Widget build(BuildContext context) {
    final r = request;
    final status = removed
        ? 'Request removed'
        : r == null
            ? 'Loading'
            : splitRequestStatusText(r, userId);
    final note = card.note;
    final tripTitle = card.tripTitle;
    return Align(
      alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        key: const Key('splitRequestCard'),
        margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        padding: const EdgeInsets.all(14),
        constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.78),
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
                Icon(LucideIcons.handCoins, size: 16, color: AppTheme.textMuted(context)),
                const SizedBox(width: 6),
                Text('Payment request',
                    style: AppTextStyles.caption(color: AppTheme.textMuted(context))),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              splitRequestAmountText(card.currency, card.amountMinor),
              style: AppTextStyles.bodyBold(color: AppTheme.textPrimary(context)),
            ),
            if (note.isNotEmpty) ...[
              const SizedBox(height: 2),
              Text(note, style: AppTextStyles.body(color: AppTheme.textPrimary(context))),
            ],
            if (tripTitle.isNotEmpty) ...[
              const SizedBox(height: 2),
              Text(
                tripTitle,
                style: AppTextStyles.caption(color: AppTheme.textMuted(context, opacity: 0.8)),
              ),
            ],
            const SizedBox(height: 8),
            Semantics(
              label: 'Status: $status',
              child: Text(
                status,
                key: const Key('splitRequestStatus'),
                style: AppTextStyles.caption(color: AppTheme.textPrimary(context))
                    .copyWith(fontWeight: FontWeight.w700),
              ),
            ),
            if (r != null && !removed) ...[
              const SizedBox(height: 6),
              SplitRequestActions(request: r, userId: userId, onChanged: onChanged),
            ],
          ],
        ),
      ),
    );
  }
}
