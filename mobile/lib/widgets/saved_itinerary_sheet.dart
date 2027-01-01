import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../components/global_snackbar.dart';
import '../components/sheet_messenger.dart';
import '../data/app_exception.dart';
import '../models/shared_itinerary.dart';
import '../providers/auth_provider.dart';
import '../providers/repository_providers.dart';
import '../providers/trip_providers.dart';
import '../theme/app_theme.dart';

/// Opens [itinerary] from a chat card, with a button to save it as a trip.
Future<void> showSharedItinerarySheet(BuildContext context, SharedItinerary itinerary) {
  return showFormSheet<void>(
    context,
    builder: (_) => SharedItinerarySheet(itinerary: itinerary),
  );
}

/// Shows a received itinerary by day and saves it as a new trip of the
/// receiver's own, using the normal trip and itinerary APIs. The receiver can
/// move the dates; the activities shift by the same number of days.
class SharedItinerarySheet extends ConsumerStatefulWidget {
  const SharedItinerarySheet({super.key, required this.itinerary});

  final SharedItinerary itinerary;

  @override
  ConsumerState<SharedItinerarySheet> createState() => _SharedItinerarySheetState();
}

class _SharedItinerarySheetState extends ConsumerState<SharedItinerarySheet> {
  late DateTime _start = widget.itinerary.startDate;
  late DateTime _end = widget.itinerary.endDate;
  bool _saving = false;

  Future<void> _pickDates() async {
    final now = DateTime.now();
    final first = DateTime(now.year - 1, now.month, now.day);
    final last = DateTime(now.year + 2, now.month, now.day);
    final picked = await showDateRangePicker(
      context: context,
      firstDate: _start.isBefore(first) ? _start : first,
      lastDate: _end.isAfter(last) ? _end : last,
      initialDateRange: DateTimeRange(start: _start, end: _end),
    );
    if (picked == null) return;
    setState(() {
      _start = DateTime.utc(picked.start.year, picked.start.month, picked.start.day);
      _end = DateTime.utc(picked.end.year, picked.end.month, picked.end.day);
    });
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);
    final userId = (await ref.read(authProvider.future))?.id;
    if (userId == null) {
      if (mounted) setState(() => _saving = false);
      return;
    }
    final shared = widget.itinerary;
    final shift = _start.difference(shared.startDate).inDays;
    String? tripId;
    try {
      tripId = await ref.read(tripRepositoryProvider).addTrip(
            userId: userId,
            title: shared.title,
            destination: shared.destination,
            startDate: _start,
            endDate: _end,
          );
      if (tripId == null) {
        if (mounted) SheetMessenger.show(context, "Couldn't save the trip. Please try again.");
        return;
      }
      await ref.read(itineraryRepositoryProvider).addItems(
        userId: userId,
        tripId: tripId,
        items: [
          for (final item in shared.items)
            (
              text: item.text,
              date: DateTime.utc(item.date.year, item.date.month, item.date.day + shift),
              priority: item.priority,
              location: item.location,
            ),
        ],
      );
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      unawaited(ref.read(tripsProvider(userId).notifier).refresh(afterWrite: true));
      Navigator.pop(context);
      messenger.showSnackBar(
        const SnackBar(content: Text('Saved to your trips'), backgroundColor: Colors.green),
      );
    } on AppException catch (error) {
      if (!mounted) return;
      if (tripId == null) {
        SheetMessenger.show(context, saveErrorMessage(error));
        return;
      }
      // The trip exists but some activities are missing. Saving again would
      // make a second trip, so close and say what happened.
      unawaited(ref.read(tripsProvider(userId).notifier).refresh(afterWrite: true));
      GlobalSnackbar.show(
        context,
        'The trip was saved, but its activities could not be added. '
        'Open the trip to add them.',
      );
      Navigator.pop(context);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final shared = widget.itinerary;
    final full = DateFormat('d MMM yyyy');
    final shift = _start.difference(shared.startDate).inDays;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(shared.title, style: AppTextStyles.appBarTitle(color: AppTheme.textPrimary(context))),
          const SizedBox(height: 2),
          Text(shared.destination,
              style: AppTextStyles.caption(color: AppTheme.textMuted(context, opacity: 0.7))),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(LucideIcons.calendarRange),
            title: Text('${full.format(_start)} — ${full.format(_end)}'),
            trailing: TextButton(onPressed: _saving ? null : _pickDates, child: const Text('Change')),
          ),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              children: [
                for (final entry in shared.byDay.entries) ...[
                  Padding(
                    padding: const EdgeInsets.only(top: 8, bottom: 2),
                    child: Text(
                      DateFormat('EEEE, d MMMM').format(
                        DateTime.utc(entry.key.year, entry.key.month, entry.key.day + shift),
                      ),
                      style: AppTextStyles.label(
                        weight: FontWeight.w700,
                        color: AppTheme.textMuted(context, opacity: 0.6),
                      ),
                    ),
                  ),
                  for (final item in entry.value)
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text(item.text),
                      subtitle: item.location.isEmpty ? null : Text(item.location),
                    ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: _saving ? null : _save,
            child: _saving
                ? const SizedBox(
                    height: 20,
                    width: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('Save as my trip'),
          ),
        ],
      ),
    );
  }
}
