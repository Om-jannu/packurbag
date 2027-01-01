import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/app_exception.dart';
import '../data/repositories/ai_repository.dart';
import '../models/trip.dart';
import '../providers/auth_provider.dart';
import '../providers/repository_providers.dart';
import '../providers/trip_providers.dart';
import '../theme/app_theme.dart';
import '../utils.dart';
import '../widgets/app_text_field.dart';
import '../widgets/sub_screen_header.dart';

/// Mirrors server/src/routes/ai.routes.ts MAX_BOOKING_TEXT_LENGTH.
const maxBookingTextLength = 6000;

/// SharedPreferences flag: this phone has shown the "your text is sent" notice.
const bookingImportNoticeKey = 'bookingImportNoticeAccepted_v1';

IconData _kindIcon(BookingKind kind) => switch (kind) {
      BookingKind.flight => LucideIcons.plane,
      BookingKind.hotel => LucideIcons.bed,
      BookingKind.train => LucideIcons.trainFront,
      BookingKind.cab => LucideIcons.car,
      BookingKind.other => LucideIcons.ticket,
    };

class _Draft {
  _Draft(BookingDraft draft)
      : kind = draft.kind,
        date = draft.date,
        text = TextEditingController(text: draft.text),
        location = TextEditingController(text: draft.location);
  final BookingKind kind;
  final DateTime date;
  final TextEditingController text;
  final TextEditingController location;
  bool selected = true;
}

/// Reads a pasted booking email or message into itinerary item drafts for
/// review. The pasted text goes to the server and the AI provider only after
/// a one-time notice is accepted, and it is cleared when the screen closes.
/// The documents vault is never involved.
class BookingImportScreen extends ConsumerStatefulWidget {
  const BookingImportScreen({super.key, required this.trip});

  final Trip trip;

  @override
  ConsumerState<BookingImportScreen> createState() => _BookingImportScreenState();
}

class _BookingImportScreenState extends ConsumerState<BookingImportScreen> {
  final _pasted = TextEditingController();
  List<_Draft>? _drafts;
  bool _reading = false;
  bool _adding = false;
  bool _noticeAccepted = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _ensureNotice());
  }

  @override
  void dispose() {
    _pasted.clear();
    _pasted.dispose();
    _disposeDrafts();
    super.dispose();
  }

  void _disposeDrafts() {
    for (final d in _drafts ?? const <_Draft>[]) {
      d.text.dispose();
      d.location.dispose();
    }
  }

  Future<void> _ensureNotice() async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(bookingImportNoticeKey) ?? false) {
      if (mounted) setState(() => _noticeAccepted = true);
      return;
    }
    if (!mounted) return;
    final accepted = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: const Text('Before you paste'),
        content: const Text(
          "The text you paste is sent to Packurbag's server and to the AI "
          'provider (Groq) to read it. It is not stored. Do not paste passport '
          'or card numbers.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('I understand')),
        ],
      ),
    );
    if (accepted == true) {
      await prefs.setBool(bookingImportNoticeKey, true);
      if (mounted) setState(() => _noticeAccepted = true);
    } else if (mounted) {
      Navigator.of(context).pop();
    }
  }

  Future<void> _extract() async {
    final text = _pasted.text.trim();
    if (text.isEmpty) {
      setState(() => _error = 'Paste a booking email or message first.');
      return;
    }
    setState(() {
      _reading = true;
      _error = null;
    });
    try {
      final drafts = await ref.read(aiRepositoryProvider).parseBooking(text);
      if (!mounted) return;
      if (drafts.isEmpty) {
        setState(() => _error = "Couldn't find a booking in that text.");
        return;
      }
      _disposeDrafts();
      setState(() => _drafts = [for (final d in drafts) _Draft(d)]);
    } on AppException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _reading = false);
    }
  }

  List<_Draft> get _chosen => [
        for (final d in _drafts ?? const <_Draft>[])
          if (d.selected && d.text.text.trim().isNotEmpty) d,
      ];

  bool _outsideTrip(DateTime date) =>
      date.isBefore(calendarDayOf(widget.trip.startDate)) || date.isAfter(calendarDayOf(widget.trip.endDate));

  Future<void> _addSelected() async {
    final userId = ref.read(authProvider).value?.id;
    if (userId == null || _chosen.isEmpty) return;
    setState(() {
      _adding = true;
      _error = null;
    });
    try {
      final chosen = _chosen;
      await ref.read(itineraryRepositoryProvider).addItems(
        userId: userId,
        tripId: widget.trip.id,
        items: [
          for (final d in chosen)
            (text: d.text.text.trim(), date: d.date, priority: 0, location: d.location.text.trim()),
        ],
      );
      unawaited(ref.read(tripsProvider(userId).notifier).refresh(afterWrite: true));
      if (!mounted) return;
      final count = chosen.length;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Added $count ${count == 1 ? 'item' : 'items'} to ${widget.trip.title}')),
      );
      Navigator.of(context).pop();
    } on AppException catch (error) {
      if (mounted) setState(() => _error = saveErrorMessage(error));
    } finally {
      if (mounted) setState(() => _adding = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    // Keeps the signed-in user loaded for the add button.
    ref.watch(authProvider);
    final drafts = _drafts;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            const SubScreenHeader(title: 'Import booking'),
            Expanded(
              child: !_noticeAccepted
                  ? const SizedBox.shrink()
                  : drafts == null
                      ? _buildPaste(context)
                      : _buildReview(context, drafts),
            ),
          ],
        ),
      ),
    );
  }

  Widget _errorText(BuildContext context) => _error == null
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Text(
            _error!,
            key: const Key('booking-error'),
            style: AppTextStyles.body(color: Theme.of(context).colorScheme.error),
          ),
        );

  Widget _buildPaste(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Text(
          'Paste a flight, hotel, train or cab confirmation. You review what is '
          'found before anything is added to ${widget.trip.title}.',
          style: AppTextStyles.body(color: AppTheme.textPrimary(context)),
        ),
        const SizedBox(height: 16),
        AppTextField(
          controller: _pasted,
          label: 'Paste the booking text here',
          maxLength: maxBookingTextLength,
          maxLines: 8,
          keyboardType: TextInputType.multiline,
        ),
        const SizedBox(height: 16),
        _errorText(context),
        PrimaryButton(label: 'Extract', busy: _reading, onPressed: _extract),
      ],
    );
  }

  Widget _buildReview(BuildContext context, List<_Draft> drafts) {
    final fmt = DateFormat('EEE, d MMM yyyy');
    final count = _chosen.length;
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                'Check each booking, edit it if needed and untick any you do not want.',
                style: AppTextStyles.caption(color: AppTheme.textMuted(context)),
              ),
              for (final d in drafts)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Checkbox(value: d.selected, onChanged: (v) => setState(() => d.selected = v ?? false)),
                    Padding(
                      padding: const EdgeInsets.only(top: 14, right: 8),
                      child: Icon(_kindIcon(d.kind), size: 20, color: AppTheme.textMuted(context)),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          TextField(
                            controller: d.text,
                            maxLength: 200,
                            maxLines: null,
                            onChanged: (_) => setState(() {}),
                            decoration: const InputDecoration(isDense: true, counterText: ''),
                          ),
                          TextField(
                            controller: d.location,
                            maxLength: 200,
                            decoration: const InputDecoration(isDense: true, counterText: '', hintText: 'Place'),
                          ),
                          Padding(
                            padding: const EdgeInsets.only(top: 4, bottom: 8),
                            child: Text(
                              _outsideTrip(d.date)
                                  ? '${fmt.format(d.date)} (outside the trip dates)'
                                  : fmt.format(d.date),
                              style: AppTextStyles.caption(
                                color: _outsideTrip(d.date)
                                    ? Theme.of(context).colorScheme.error
                                    : AppTheme.textMuted(context),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
          child: Column(
            children: [
              _errorText(context),
              PrimaryButton(
                label: 'Add selected ($count)',
                busy: _adding,
                onPressed: count == 0 ? null : _addSelected,
              ),
              TextButton(
                onPressed: _adding ? null : () => setState(() => _drafts = null),
                child: const Text('Back to the pasted text'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
