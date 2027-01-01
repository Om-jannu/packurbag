import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../models/split_request.dart';
import '../theme/app_theme.dart';
import '../utils/split_request_flow.dart';
import '../utils/split_request_text.dart';

/// The buttons a person may use on [request], by role and status. The server
/// enforces the same rules; this only hides what would be refused.
///
/// Payer, pending: Pay with UPI (INR with a UPI id the requester included),
/// I paid, Decline. Requester, pending: Cancel. Requester, paid claimed:
/// Confirm received and Cancel. Nothing else, and nothing once settled.
/// "I paid" is the payer's word only; the requester decides when the money
/// has arrived.
class SplitRequestActions extends ConsumerStatefulWidget {
  const SplitRequestActions({
    super.key,
    required this.request,
    required this.userId,
    this.onChanged,
  });

  final SplitRequest request;
  final String? userId;

  /// Called with the updated request after an action went through.
  final ValueChanged<SplitRequest>? onChanged;

  @override
  ConsumerState<SplitRequestActions> createState() => _SplitRequestActionsState();
}

class _SplitRequestActionsState extends ConsumerState<SplitRequestActions> {
  bool _busy = false;

  Future<void> _run(Future<SplitRequest?> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final updated = await action();
      if (updated != null) widget.onChanged?.call(updated);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _act(SplitRequestAction action) =>
      _run(() => runSplitRequestAction(context, ref, widget.request, action));

  Future<void> _iPaid() async {
    if (!await confirmIPaid(context)) return;
    await _act(SplitRequestAction.paid);
  }

  Future<void> _payWithUpi() => _run(() async {
        await payRequestAndClaim(context, ref, widget.request);
        return null;
      });

  @override
  Widget build(BuildContext context) {
    final r = widget.request;
    final role = r.roleOf(widget.userId);
    final buttons = <Widget>[];
    Widget? note;
    if (role == SplitRequestRole.payer && r.status == SplitRequestStatus.pending) {
      if (r.canPayWithUpi) {
        buttons.add(FilledButton(
          key: const Key('requestPayWithUpi'),
          onPressed: _busy ? null : _payWithUpi,
          child: const Text('Pay with UPI'),
        ));
      }
      buttons.add(OutlinedButton(
        key: const Key('requestIPaid'),
        onPressed: _busy ? null : _iPaid,
        child: const Text('I paid'),
      ));
      buttons.add(TextButton(
        key: const Key('requestDecline'),
        onPressed: _busy ? null : () => _act(SplitRequestAction.decline),
        child: const Text('Decline'),
      ));
    } else if (role == SplitRequestRole.requester && r.status == SplitRequestStatus.pending) {
      buttons.add(TextButton(
        key: const Key('requestCancel'),
        onPressed: _busy ? null : () => _act(SplitRequestAction.cancel),
        child: const Text('Cancel'),
      ));
    } else if (role == SplitRequestRole.requester && r.status == SplitRequestStatus.paidClaimed) {
      note = Text(
        splitRequestCheckMoneyText,
        style: AppTextStyles.caption(color: AppTheme.textMuted(context, opacity: 0.8)),
      );
      buttons.add(FilledButton(
        key: const Key('requestConfirm'),
        onPressed: _busy ? null : () => _act(SplitRequestAction.confirm),
        child: const Text('Confirm received'),
      ));
      buttons.add(TextButton(
        key: const Key('requestCancel'),
        onPressed: _busy ? null : () => _act(SplitRequestAction.cancel),
        child: const Text('Cancel'),
      ));
    }
    if (buttons.isEmpty && note == null) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (note != null) ...[note, const SizedBox(height: 6)],
        if (buttons.isNotEmpty) Wrap(spacing: 8, runSpacing: 4, children: buttons),
      ],
    );
  }
}
