import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../components/sheet_messenger.dart';
import '../data/app_exception.dart';
import '../models/nearby_traveler.dart';
import '../models/split_request.dart';
import '../models/trip.dart';
import '../providers/auth_provider.dart';
import '../providers/repository_providers.dart';
import '../providers/split_providers.dart';
import '../providers/split_request_providers.dart';
import '../theme/app_theme.dart';
import '../utils/split_request_text.dart';
import '../utils/split_share.dart';
import 'sub_screen_header.dart';
import 'traveler_picker_sheet.dart';

/// What [showSendSplitRequestSheet] returns after a request was sent.
class SentSplitRequest {
  const SentSplitRequest({required this.request, required this.travelerName});
  final SplitRequest request;
  final String travelerName;
}

/// "Send request": asks a nearby traveler you can chat with for [amount].
/// Nothing is sent until the user taps Send. The requester's UPI id goes out
/// only when the user switches it on (default off).
Future<SentSplitRequest?> showSendSplitRequestSheet(
  BuildContext context, {
  required Trip trip,
  required double amount,
  required String currency,
}) {
  return showFormSheet<SentSplitRequest>(
    context,
    builder: (_) => SendSplitRequestSheet(trip: trip, amount: amount, currency: currency),
  );
}

class SendSplitRequestSheet extends ConsumerStatefulWidget {
  const SendSplitRequestSheet({
    super.key,
    required this.trip,
    required this.amount,
    required this.currency,
    this.pickTraveler,
  });

  final Trip trip;
  final double amount;
  final String currency;

  /// Replaced in tests; the real one opens the nearby travelers list.
  final Future<NearbyTraveler?> Function(BuildContext context)? pickTraveler;

  @override
  ConsumerState<SendSplitRequestSheet> createState() => _SendSplitRequestSheetState();
}

class _SendSplitRequestSheetState extends ConsumerState<SendSplitRequestSheet> {
  late final TextEditingController _amount =
      TextEditingController(text: widget.amount.toStringAsFixed(2));
  late final TextEditingController _note =
      TextEditingController(text: _cap(tripPaymentNote(widget.trip), 100));
  // The same id on every retry of this sheet, so a request that reached the
  // server but whose answer got lost is not created twice.
  late final String _clientRequestId =
      '${DateTime.now().microsecondsSinceEpoch}-${Random.secure().nextInt(1 << 31)}';
  NearbyTraveler? _traveler;
  bool _includeTrip = true;
  bool _includeUpi = false;
  bool _sending = false;
  String? _amountError;

  static String _cap(String s, int max) => s.length <= max ? s : s.substring(0, max);

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  int? _parseMinor() {
    final value = double.tryParse(_amount.text.trim().replaceAll(',', ''));
    if (value == null || !value.isFinite) return null;
    final minor = (value * 100).round();
    if (minor < 1 || minor > 100000000) return null;
    return minor;
  }

  Future<void> _choose() async {
    final pick = widget.pickTraveler ?? showTravelerPicker;
    final traveler = await pick(context);
    if (traveler != null && mounted) setState(() => _traveler = traveler);
  }

  Future<void> _send(String? ownUpi) async {
    if (_sending) return;
    final traveler = _traveler;
    final userId = ref.read(authProvider).value?.id;
    final minor = _parseMinor();
    if (minor == null) {
      setState(() => _amountError = 'Enter an amount from 0.01 to 1,000,000');
      return;
    }
    if (traveler == null || userId == null) return;
    setState(() {
      _amountError = null;
      _sending = true;
    });
    try {
      final result = await ref.read(splitRequestRepositoryProvider).create(
            payerId: traveler.userId,
            amountMinor: minor,
            currency: widget.currency,
            note: _note.text.trim(),
            tripTitle: _includeTrip ? widget.trip.title.trim() : '',
            requesterUpiId: _includeUpi && widget.currency == 'INR' ? ownUpi : null,
            clientRequestId: _clientRequestId,
          );
      ref.read(splitRequestActionsProvider).created(userId, result.request);
      if (!mounted) return;
      Navigator.pop(context, SentSplitRequest(request: result.request, travelerName: traveler.username));
    } on AppException catch (error) {
      if (mounted) {
        setState(() => _sending = false);
        SheetMessenger.show(context, error.message);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final userId = ref.watch(authProvider).value?.id;
    final savedUpi = userId == null ? null : ref.watch(splitUpiIdProvider(userId)).value;
    final ownUpi = savedUpi == null ? null : normalizeUpiId(savedUpi);
    final canIncludeUpi = widget.currency == 'INR' && ownUpi != null;
    final muted = AppTheme.textMuted(context, opacity: 0.7);
    final minor = _parseMinor();
    final traveler = _traveler;
    final preview = [
      if (traveler != null) 'To ${traveler.username}',
      'Payment request: ${splitRequestAmountText(widget.currency, minor ?? 0)}',
      if (_note.text.trim().isNotEmpty) _note.text.trim(),
      if (_includeTrip && widget.trip.title.trim().isNotEmpty) widget.trip.title.trim(),
      if (_includeUpi && canIncludeUpi) 'Your UPI ID: $ownUpi',
    ];
    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 20,
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Send request',
                style: AppTextStyles.appBarTitle(color: AppTheme.textPrimary(context))),
            const SizedBox(height: 12),
            OutlinedButton(
              key: const Key('chooseTraveler'),
              onPressed: _sending ? null : _choose,
              child: Text(traveler == null ? 'Choose a nearby traveler' : 'To: ${traveler.username}'),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('requestAmount'),
              controller: _amount,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              onChanged: (_) => setState(() => _amountError = null),
              decoration: InputDecoration(
                labelText: 'Amount (${widget.currency})',
                errorText: _amountError,
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              key: const Key('requestNote'),
              controller: _note,
              maxLength: 100,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(labelText: 'Note'),
            ),
            SwitchListTile(
              key: const Key('includeTripSwitch'),
              contentPadding: EdgeInsets.zero,
              title: const Text('Include trip name'),
              value: _includeTrip,
              onChanged: _sending ? null : (v) => setState(() => _includeTrip = v),
            ),
            if (canIncludeUpi)
              SwitchListTile(
                key: const Key('includeUpiSwitch'),
                contentPadding: EdgeInsets.zero,
                title: const Text('Include my UPI ID so they can pay'),
                subtitle: Text(ownUpi, style: AppTextStyles.caption(color: muted)),
                value: _includeUpi,
                onChanged: _sending ? null : (v) => setState(() => _includeUpi = v),
              )
            else
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  widget.currency == 'INR'
                      ? 'Save your UPI ID in Split expenses to let them pay with UPI. '
                          'Without it they can still tell you they paid.'
                      : 'This request is for information. Pay with UPI is only for INR.',
                  key: const Key('noUpiHint'),
                  style: AppTextStyles.caption(color: muted),
                ),
              ),
            Container(
              key: const Key('requestPreview'),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppTheme.surfaceInput(context),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('What they will see', style: AppTextStyles.label(color: muted)),
                  const SizedBox(height: 4),
                  for (final line in preview)
                    Text(line, style: AppTextStyles.body(color: AppTheme.textPrimary(context))),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Text(
              "Packurbag can't send alerts when the app is closed. They will see this when they open the app.",
              key: const Key('requestLimitation'),
              style: AppTextStyles.caption(color: muted),
            ),
            const SizedBox(height: 12),
            PrimaryButton(
              label: 'Send request',
              busy: _sending,
              onPressed: traveler == null ? null : () => _send(ownUpi),
            ),
          ],
        ),
      ),
    );
  }
}
