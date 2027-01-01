import 'package:intl/intl.dart';

import '../models/split_request.dart';

/// The status of [r] in words, from [userId]'s point of view. It never says
/// a payment happened as a fact: "paid_claimed" is only what the payer said,
/// and only the requester can confirm the money arrived.
String splitRequestStatusText(SplitRequest r, String? userId) {
  final role = r.roleOf(userId);
  final me = role == SplitRequestRole.requester;
  final payer = role == SplitRequestRole.payer ? 'you' : r.payerName;
  final requester = me ? 'you' : r.requesterName;
  switch (r.status) {
    case SplitRequestStatus.pending:
      return role == SplitRequestRole.payer ? 'Waiting for you' : 'Waiting for ${r.payerName}';
    case SplitRequestStatus.paidClaimed:
      return role == SplitRequestRole.payer
          ? 'You said you paid. Waiting for ${r.requesterName} to confirm.'
          : '${r.payerName} says they paid. Not confirmed yet.';
    case SplitRequestStatus.confirmed:
      return 'Confirmed by $requester';
    case SplitRequestStatus.declined:
      return 'Declined by $payer';
    case SplitRequestStatus.cancelled:
      return 'Cancelled by $requester';
    case SplitRequestStatus.expired:
      return 'Expired';
    case SplitRequestStatus.unknown:
      return 'Updated';
  }
}

/// One line of the history, e.g. "Asha asked" or "Ravi said they paid".
String splitRequestEventText(SplitRequest r, SplitRequestEvent e, String? userId) {
  final byRequester = e.by == 'requester';
  final byPayer = e.by == 'payer';
  final who = byRequester
      ? (r.requesterId == userId ? 'You' : r.requesterName)
      : byPayer
          ? (r.payerId == userId ? 'You' : r.payerName)
          : 'Packurbag';
  final you = who == 'You';
  switch (e.status) {
    case SplitRequestStatus.pending:
      return you ? 'You asked' : '$who asked';
    case SplitRequestStatus.paidClaimed:
      return you ? 'You said you paid' : '$who said they paid';
    case SplitRequestStatus.confirmed:
      return you ? 'You confirmed you received it' : '$who confirmed they received it';
    case SplitRequestStatus.declined:
      return you ? 'You declined' : '$who declined';
    case SplitRequestStatus.cancelled:
      return you ? 'You cancelled' : '$who cancelled';
    case SplitRequestStatus.expired:
      return 'Expired';
    case SplitRequestStatus.unknown:
      return 'Updated';
  }
}

String splitRequestAmountText(String currency, int amountMinor) =>
    '$currency ${NumberFormat('#,##0.00').format(amountMinor / 100)}';

/// The line shown with the requester's buttons while a claim waits for them.
const splitRequestCheckMoneyText =
    'Check your bank or UPI app for the money. A screenshot is not proof.';

const splitRequestIPaidWarning =
    'Only tell them you paid if you did. They will check and confirm.';
