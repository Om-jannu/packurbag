import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../components/sheet_messenger.dart';
import '../models/trip.dart';
import '../providers/repository_providers.dart';
import '../theme/app_theme.dart';
import '../utils/itinerary_pdf.dart';
import '../utils/itinerary_share.dart';
import 'traveler_picker_sheet.dart';

/// Opens the "Share itinerary" sheet for [trip].
Future<void> showShareItinerarySheet(BuildContext context, Trip trip) {
  return showFormSheet<void>(context, builder: (_) => ShareItinerarySheet(trip: trip));
}

/// Lets the user choose the whole trip or one day, then share it as text, as a
/// calendar file, or in chat. Only the builders in itinerary_share.dart feed
/// these actions, so budget, expenses and documents are never included.
class ShareItinerarySheet extends ConsumerStatefulWidget {
  const ShareItinerarySheet({super.key, required this.trip});

  final Trip trip;

  @override
  ConsumerState<ShareItinerarySheet> createState() => _ShareItinerarySheetState();
}

class _ShareItinerarySheetState extends ConsumerState<ShareItinerarySheet> {
  late final List<DateTime> _days = daysWithItems(widget.trip);
  bool _wholeTrip = true;
  late DateTime _day = _days.first;
  bool _busy = false;

  DateTime? get _selectedDay => _wholeTrip ? null : _day;

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } catch (_) {
      if (mounted) SheetMessenger.show(context, "Couldn't share. Please try again.");
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _shareText() => _run(() {
        final text = buildItineraryText(widget.trip, day: _selectedDay);
        return ref.read(shareServiceProvider).shareText(text, subject: widget.trip.title);
      });

  Future<void> _shareIcs() => _run(() {
        final ics = buildIcs(widget.trip, day: _selectedDay);
        return ref.read(shareServiceProvider).shareFile(
              fileName: shareFileName(widget.trip.title, 'ics'),
              content: ics,
              mimeType: 'text/calendar',
            );
      });

  Future<void> _sharePdf() => _run(() async {
        final missing = await unsupportedCharacters(
          itineraryPdfText(widget.trip, day: _selectedDay),
        );
        if (missing.isNotEmpty) {
          if (!mounted) return;
          final choice = await showDialog<_PdfChoice>(
            context: context,
            builder: (_) => _UnsupportedCharactersDialog(characters: missing),
          );
          if (choice == _PdfChoice.text) {
            if (!mounted) return;
            final text = buildItineraryText(widget.trip, day: _selectedDay);
            await ref.read(shareServiceProvider).shareText(text, subject: widget.trip.title);
            return;
          }
          if (choice != _PdfChoice.pdf) return;
        }
        final bytes = await buildItineraryPdf(widget.trip, day: _selectedDay);
        if (!mounted) return;
        await ref.read(shareServiceProvider).shareBytes(
              fileName: shareFileName(widget.trip.title, 'pdf'),
              bytes: bytes,
              mimeType: 'application/pdf',
            );
      });

  Future<void> _sendInChat() async {
    final result = chatParts(widget.trip, day: _selectedDay);
    await _pickTraveler(
      [for (final part in result.parts) OutgoingMessage(part)],
      result.omittedItems,
    );
  }

  Future<void> _sendCard() async {
    final card = buildCardShare(widget.trip, day: _selectedDay);
    await _pickTraveler(
      [OutgoingMessage(card.text, type: 'itinerary', payload: card.payload)],
      card.omittedItems,
    );
  }

  Future<void> _pickTraveler(List<OutgoingMessage> messages, int omitted) async {
    final sent = await showFormSheet<bool>(
      context,
      builder: (_) => TravelerPickerSheet(messages: messages, omittedItems: omitted),
    );
    if (sent == true && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Share itinerary',
              style: AppTextStyles.appBarTitle(color: AppTheme.textPrimary(context))),
          const SizedBox(height: 4),
          Text(
            'Only the itinerary is shared: no budget, expenses or documents.',
            style: AppTextStyles.caption(color: AppTheme.textMuted(context, opacity: 0.7)),
          ),
          const SizedBox(height: 16),
          SegmentedButton<bool>(
            segments: const [
              ButtonSegment(value: true, label: Text('Whole trip')),
              ButtonSegment(value: false, label: Text('One day')),
            ],
            selected: {_wholeTrip},
            onSelectionChanged: (value) => setState(() => _wholeTrip = value.first),
          ),
          if (!_wholeTrip) ...[
            const SizedBox(height: 12),
            DropdownButtonFormField<DateTime>(
              initialValue: _day,
              decoration: const InputDecoration(labelText: 'Day'),
              items: [
                for (final day in _days)
                  DropdownMenuItem(value: day, child: Text(DateFormat('EEEE, d MMMM').format(day))),
              ],
              onChanged: (value) {
                if (value != null) setState(() => _day = value);
              },
            ),
          ],
          const SizedBox(height: 12),
          _ActionTile(
            icon: LucideIcons.share2,
            title: 'Share as text',
            subtitle: 'WhatsApp, email, notes or any app',
            onTap: _busy ? null : _shareText,
          ),
          _ActionTile(
            icon: LucideIcons.calendarPlus,
            title: 'Share calendar file (.ics)',
            subtitle: 'Opens in a calendar app',
            onTap: _busy ? null : _shareIcs,
          ),
          _ActionTile(
            icon: LucideIcons.fileText,
            title: 'Share as PDF',
            subtitle: _busy ? 'Preparing…' : 'A clean page to print or save',
            onTap: _busy ? null : _sharePdf,
          ),
          _ActionTile(
            icon: LucideIcons.messageCircle,
            title: 'Send in chat',
            subtitle: 'Text message to a nearby traveler',
            onTap: _busy ? null : _sendInChat,
          ),
          _ActionTile(
            icon: LucideIcons.mapPinned,
            title: 'Send itinerary card',
            subtitle: 'They can save it as their own trip',
            onTap: _busy ? null : _sendCard,
          ),
        ],
      ),
    );
  }
}

enum _PdfChoice { pdf, text }

class _UnsupportedCharactersDialog extends StatelessWidget {
  const _UnsupportedCharactersDialog({required this.characters});
  final Set<String> characters;

  @override
  Widget build(BuildContext context) {
    final shown = characters.take(8).join(' ');
    final more = characters.length > 8 ? ' …' : '';
    return AlertDialog(
      title: const Text("Some characters may not print"),
      content: Text(
        'The PDF font has no letters for: $shown$more\n\n'
        'They would show up blank. Share as text instead?',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, _PdfChoice.pdf),
          child: const Text('Share anyway'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, _PdfChoice.text),
          child: const Text('Share as text'),
        ),
      ],
    );
  }
}

class _ActionTile extends StatelessWidget {
  const _ActionTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(icon),
      title: Text(title),
      subtitle: Text(subtitle),
      enabled: onTap != null,
      onTap: onTap,
    );
  }
}
