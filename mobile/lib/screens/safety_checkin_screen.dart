import 'dart:async';

import 'package:android_intent_plus/android_intent.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../data/repositories/check_in_repository.dart';
import '../providers/repository_providers.dart';
import '../services/notification_service.dart';
import '../theme/app_theme.dart';
import '../widgets/sub_screen_header.dart';

/// Text shown in the "Good to know" note, kept here so tests can check it.
const checkInLimitationsNote =
    'Android may delay or block alerts if battery saver or app battery optimization is on. '
    'Allow Packurbag to run unrestricted in battery settings. Exact alarms and full-screen alerts '
    'are separate permissions you may need to allow. This is a convenience that opens the SOS screen. '
    'It does not contact anyone by itself and is not a substitute for emergency services.';

/// Opens the system battery-optimization list. Needs no permission.
Future<void> openBatterySettings() async {
  await const AndroidIntent(action: 'android.settings.IGNORE_BATTERY_OPTIMIZATION_SETTINGS').launch();
}

/// "Check in within N minutes": a reminder before the time is up, then a loud
/// alert that opens the SOS countdown. Nothing here calls anyone.
class SafetyCheckInScreen extends ConsumerStatefulWidget {
  const SafetyCheckInScreen({super.key, this.openBatterySettingsPage = openBatterySettings});

  final Future<void> Function() openBatterySettingsPage;

  @override
  ConsumerState<SafetyCheckInScreen> createState() => _SafetyCheckInScreenState();
}

class _SafetyCheckInScreenState extends ConsumerState<SafetyCheckInScreen> {
  CheckInState? _state;
  bool _loaded = false;
  bool _busy = false;
  int _selected = 30;
  final _custom = TextEditingController();
  String? _customError;
  String? _message;
  Timer? _ticker;

  NotificationService get _service => ref.read(notificationServiceProvider);

  @override
  void initState() {
    super.initState();
    _refresh();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && _state?.status == CheckInStatus.active) setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _custom.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    final state = await _service.currentCheckIn();
    if (!mounted) return;
    setState(() {
      _state = state;
      _loaded = true;
    });
  }

  int? _chosenMinutes() {
    if (_selected != 0) return _selected;
    final minutes = int.tryParse(_custom.text.trim());
    if (minutes == null || minutes < checkInMinMinutes || minutes > checkInMaxMinutes) {
      setState(() => _customError = 'Enter $checkInMinMinutes to $checkInMaxMinutes minutes');
      return null;
    }
    setState(() => _customError = null);
    return minutes;
  }

  Future<void> _start() async {
    final minutes = _chosenMinutes();
    if (minutes == null || _busy) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    var askPermissions = false;
    if (!await _service.canScheduleExactAlarms()) {
      if (!mounted) return;
      askPermissions = await _askAboutAlarms() ?? false;
    }
    final result = await _service.startCheckIn(minutes, askAlarmPermissions: askPermissions);
    await _refresh();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _message = switch (result.outcome) {
        CheckInStartOutcome.started when !result.exact =>
          'Check-in started. Your phone may deliver the alert a few minutes late.',
        CheckInStartOutcome.started => null,
        CheckInStartOutcome.notificationsBlocked =>
          'Notifications are off, so the check-in cannot alert you. Allow notifications for Packurbag and try again.',
        CheckInStartOutcome.invalidMinutes => 'Pick between $checkInMinMinutes and $checkInMaxMinutes minutes.',
        CheckInStartOutcome.failed => "Couldn't start the check-in. Try again.",
      };
    });
  }

  Future<bool?> _askAboutAlarms() {
    return showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Allow exact alarms?'),
        content: const Text(
          'Without the exact alarms permission, Android may deliver the alert a few minutes late. '
          'Your phone will open its settings page for it, and may also ask about full-screen alerts.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Continue anyway')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Open settings')),
        ],
      ),
    );
  }

  Future<void> _confirm() async {
    await _service.confirmCheckIn();
    await _refresh();
  }

  Future<void> _cancel() async {
    await _service.cancelCheckIn();
    await _refresh();
  }

  Future<void> _extend() async {
    final result = await _service.extendCheckIn(15);
    await _refresh();
    if (!mounted) return;
    if (!result.started) setState(() => _message = "Couldn't add time. The check-in can run up to $checkInMaxMinutes minutes.");
  }

  @override
  Widget build(BuildContext context) {
    final state = _state;
    final active = state != null && state.status == CheckInStatus.active;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            const SubScreenHeader(title: 'Safety check-in'),
            Expanded(
              child: !_loaded
                  ? const Center(child: CircularProgressIndicator())
                  : ListView(
                      padding: const EdgeInsets.all(16),
                      children: [
                        if (active) _activeView(context, state) else _setupView(context, state),
                        if (_message != null) ...[
                          const SizedBox(height: 12),
                          Text(
                            _message!,
                            key: const Key('checkInMessage'),
                            style: AppTextStyles.caption(color: AppTheme.coral),
                          ),
                        ],
                        const SizedBox(height: 24),
                        _GoodToKnow(onBattery: widget.openBatterySettingsPage),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _setupView(BuildContext context, CheckInState? last) {
    final note = switch (last?.status) {
      CheckInStatus.confirmed => 'Last check-in: confirmed OK.',
      CheckInStatus.alerted => 'Last check-in: missed. The SOS screen was opened.',
      _ => null,
    };
    return Column(
      key: const Key('checkInSetup'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Check in within…',
          style: AppTextStyles.bodyBold(color: AppTheme.textPrimary(context)),
        ),
        const SizedBox(height: 4),
        Text(
          'Before the time is up you get a reminder. If you do not confirm, a loud alert opens the SOS screen. '
          'You can slide to cancel there.',
          style: AppTextStyles.caption(color: AppTheme.textMuted(context)),
        ),
        if (note != null) ...[
          const SizedBox(height: 8),
          Text(note, key: const Key('lastCheckIn'), style: AppTextStyles.caption(color: AppTheme.textMuted(context))),
        ],
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          children: [
            for (final minutes in checkInPresetMinutes)
              ChoiceChip(
                key: Key('chip$minutes'),
                label: Text('$minutes min'),
                selected: _selected == minutes,
                onSelected: (_) => setState(() => _selected = minutes),
              ),
            ChoiceChip(
              key: const Key('chipCustom'),
              label: const Text('Custom'),
              selected: _selected == 0,
              onSelected: (_) => setState(() => _selected = 0),
            ),
          ],
        ),
        if (_selected == 0) ...[
          const SizedBox(height: 12),
          TextField(
            key: const Key('customMinutes'),
            controller: _custom,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              labelText: 'Minutes ($checkInMinMinutes to $checkInMaxMinutes)',
              errorText: _customError,
            ),
          ),
        ],
        const SizedBox(height: 16),
        FilledButton(
          key: const Key('startCheckIn'),
          onPressed: _busy ? null : _start,
          child: const Text('Start check-in'),
        ),
      ],
    );
  }

  Widget _activeView(BuildContext context, CheckInState state) {
    final remaining = state.deadline.difference(DateTime.now());
    final label = remaining.isNegative ? 'Time is up' : _format(remaining);
    return Column(
      key: const Key('checkInActive'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Check in before', style: AppTextStyles.caption(color: AppTheme.textMuted(context))),
        const SizedBox(height: 4),
        Text(
          label,
          key: const Key('checkInRemaining'),
          style: AppTextStyles.display(color: AppTheme.textPrimary(context)),
        ),
        const SizedBox(height: 16),
        FilledButton(key: const Key('imOk'), onPressed: _confirm, child: const Text("I'm OK")),
        const SizedBox(height: 8),
        OutlinedButton(
          key: const Key('addTime'),
          onPressed: _extend,
          child: const Text('Add 15 minutes'),
        ),
        TextButton(
          key: const Key('cancelCheckIn'),
          onPressed: _cancel,
          child: const Text('Cancel check-in'),
        ),
      ],
    );
  }

  String _format(Duration d) {
    final h = d.inHours;
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return h > 0 ? '$h:$m:$s' : '$m:$s';
  }
}

class _GoodToKnow extends StatelessWidget {
  const _GoodToKnow({required this.onBattery});

  final Future<void> Function() onBattery;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: AppTheme.flatCard(context),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Good to know', style: AppTextStyles.bodyBold(color: AppTheme.textPrimary(context))),
          const SizedBox(height: 6),
          Text(
            checkInLimitationsNote,
            key: const Key('goodToKnow'),
            style: AppTextStyles.caption(color: AppTheme.textMuted(context)),
          ),
          TextButton(
            key: const Key('batterySettings'),
            onPressed: () async {
              try {
                await onBattery();
              } on Object {
                // No settings page to open on this phone.
              }
            },
            child: const Text('Open battery settings'),
          ),
        ],
      ),
    );
  }
}
