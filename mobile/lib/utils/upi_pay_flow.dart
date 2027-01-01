import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../data/split_models.dart';
import '../models/split_request.dart';
import '../models/trip.dart';
import '../providers/split_providers.dart';
import '../services/upi_pay_service.dart';
import 'settlement_actions.dart';
import 'split_request_text.dart';
import 'split_settlement.dart';
import 'split_share.dart';

/// How long to wait for the user to come back from their UPI app.
const upiReturnGuard = Duration(minutes: 15);

/// Pay the payee of [t] from the user's own UPI app.
///
/// Builds the standard `upi://pay` link (payee id, payee name, amount, INR,
/// note: nothing else), opens the user's UPI app, and when the user comes
/// back asks "Did you pay?". The answer is the only thing that records a
/// payment, labelled as marked by the user. The return of the UPI app, a
/// cancelled payment or a resumed screen are never treated as proof, and no
/// collect request is ever sent.
Future<void> payWithUpi(
  BuildContext context,
  WidgetRef ref, {
  required Transfer t,
  required Trip trip,
  required String currency,
  required String userId,
}) async {
  final upiId = t.to.upi;
  final link = buildUpiLink(
    upiId: upiId,
    payeeName: t.to.name,
    amount: t.amount,
    currency: currency,
    note: tripPaymentNote(trip),
  );
  if (link == null || upiId == null) return;
  // Listen before launching: the app can go to the background before launch() returns.
  final waiter = _ReturnWaiter();
  final launch = await ref.read(upiPayServiceProvider).launch(link);
  if (launch != UpiLaunch.opened) {
    waiter.cancel();
    if (context.mounted) await _showNoApp(context, upiId);
    return;
  }
  final back = await waiter.future;
  if (!back || !context.mounted) return;
  final amount = '${t.amount.toStringAsFixed(2)} $currency';
  final paid = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Did you pay?'),
      content: Text(
        'Did you pay ${t.to.name} $amount? Packurbag can\u2019t see whether a payment went through. '
        'Choose Yes only if your UPI app showed it as done.',
      ),
      actions: [
        TextButton(
          key: const Key('didPayNo'),
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Not yet'),
        ),
        TextButton(
          key: const Key('didPayYes'),
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Yes'),
        ),
      ],
    ),
  );
  if (paid != true || !context.mounted) return;
  await recordSettlement(
    context,
    ref,
    userId: userId,
    tripId: trip.id,
    fromId: t.from.id,
    toId: t.to.id,
    amountMinor: (t.amount * 100).round(),
    currency: currency,
    date: DateTime.now(),
    note: 'Paid with UPI',
    source: SettlementSource.upiPrompt,
  );
}

Future<void> _showNoApp(BuildContext context, String upiId) {
  return showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('No UPI app found on this phone'),
      content: Text(
        'Install a UPI app such as Google Pay, PhonePe or Paytm, or copy the UPI ID and pay from another phone. '
        'UPI ID: $upiId',
      ),
      actions: [
        TextButton(
          key: const Key('copyUpiId'),
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: upiId));
            if (context.mounted) Navigator.pop(context);
          },
          child: const Text('Copy UPI ID'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Close'),
        ),
      ],
    ),
  );
}

/// Completes true when the app goes to the background (the UPI app opened)
/// and then comes back to the foreground; false after [upiReturnGuard] or
/// when cancelled.
class _ReturnWaiter with WidgetsBindingObserver {
  _ReturnWaiter() {
    WidgetsBinding.instance.addObserver(this);
    _guard = Timer(upiReturnGuard, cancel);
  }

  final Completer<bool> _done = Completer<bool>();
  late final Timer _guard;
  bool _wentAway = false;

  Future<bool> get future => _done.future;

  void cancel() => _finish(false);

  void _finish(bool value) {
    if (_done.isCompleted) return;
    _guard.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _done.complete(value);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      _wentAway = true;
    } else if (state == AppLifecycleState.resumed && _wentAway) {
      _finish(true);
    }
  }
}

/// Pay a payment request from the user's own UPI app. Same rules as
/// [payWithUpi]: only the opened link, a "Did you pay?" question when the
/// user is back, and only **Yes** calls [onClaimPaid] (which tells the
/// requester "I paid"; they still have to confirm the money arrived).
Future<void> payRequestWithUpi(
  BuildContext context,
  WidgetRef ref, {
  required SplitRequest request,
  required Future<void> Function() onClaimPaid,
}) async {
  final upiId = request.requesterUpiId;
  final link = request.canPayWithUpi
      ? buildUpiLink(
          upiId: upiId,
          payeeName: request.requesterName,
          amount: request.amount,
          currency: request.currency,
          note: request.tripTitle.isNotEmpty ? request.tripTitle : request.note,
        )
      : null;
  if (link == null || upiId == null) return;
  final waiter = _ReturnWaiter();
  final launch = await ref.read(upiPayServiceProvider).launch(link);
  if (launch != UpiLaunch.opened) {
    waiter.cancel();
    if (context.mounted) await _showNoApp(context, upiId);
    return;
  }
  final back = await waiter.future;
  if (!back || !context.mounted) return;
  final paid = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Did you pay?'),
      content: Text(
        'Did you pay ${request.requesterName} ${splitRequestAmountText(request.currency, request.amountMinor)}? '
        'Packurbag can\u2019t see whether a payment went through. '
        'Choose Yes only if your UPI app showed it as done. '
        '${request.requesterName} will still check and confirm.',
      ),
      actions: [
        TextButton(
          key: const Key('didPayNo'),
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Not yet'),
        ),
        TextButton(
          key: const Key('didPayYes'),
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Yes'),
        ),
      ],
    ),
  );
  if (paid != true) return;
  await onClaimPaid();
}
