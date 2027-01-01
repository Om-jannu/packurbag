import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../components/global_snackbar.dart';
import '../data/app_exception.dart';
import '../models/split_request.dart';
import '../providers/auth_provider.dart';
import '../providers/split_request_providers.dart';
import 'upi_pay_flow.dart';

/// Does [action] on [request] through the server. The server decides whether
/// it is allowed; a refusal is shown as it is and the request is reloaded, so
/// the screen shows what the server has. Returns the updated request, or null
/// when it failed.
Future<SplitRequest?> runSplitRequestAction(
  BuildContext context,
  WidgetRef ref,
  SplitRequest request,
  SplitRequestAction action,
) async {
  final userId = ref.read(authProvider).value?.id;
  if (userId == null) return null;
  final actions = ref.read(splitRequestActionsProvider);
  try {
    return await actions.transition(userId: userId, request: request, action: action);
  } on AppException catch (error) {
    if (context.mounted) GlobalSnackbar.show(context, error.message);
    await actions.reload(userId, request.id);
    return null;
  }
}

/// Pay with UPI, then (only if the user says yes) tell the requester "I paid".
Future<void> payRequestAndClaim(BuildContext context, WidgetRef ref, SplitRequest request) {
  return payRequestWithUpi(
    context,
    ref,
    request: request,
    onClaimPaid: () async {
      await runSplitRequestAction(context, ref, request, SplitRequestAction.paid);
    },
  );
}

/// Asks before telling the requester "I paid". Returns true if confirmed.
Future<bool> confirmIPaid(BuildContext context) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Tell them you paid?'),
      content: const Text('Only tell them you paid if you did. They will check and confirm.'),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Not yet'),
        ),
        TextButton(
          key: const Key('confirmIPaid'),
          onPressed: () => Navigator.pop(context, true),
          child: const Text('I paid'),
        ),
      ],
    ),
  );
  return ok == true;
}
