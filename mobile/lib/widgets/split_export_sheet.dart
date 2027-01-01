import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../components/sheet_messenger.dart';
import '../data/split_models.dart';
import '../models/trip.dart';
import '../providers/currency_providers.dart';
import '../providers/repository_providers.dart';
import '../theme/app_theme.dart';
import '../utils/csv_encoder.dart';
import '../utils/expense_export.dart';
import '../utils/expense_pdf.dart';
import '../utils/expense_story.dart';
import '../utils/itinerary_pdf.dart';
import '../utils/settlement_image.dart';
import '../utils/share_name.dart';
import '../utils/split_settlement.dart';
import 'story_share_sheet.dart';
import 'unsupported_characters_dialog.dart';

/// Opens "Share and export" for the settle-up of [trip].
Future<void> showSplitExportSheet(
  BuildContext context, {
  required Trip trip,
  required TripSplit split,
  required SplitSummary summary,
  String? youName,
}) {
  return showFormSheet<void>(
    context,
    builder: (_) => SplitExportSheet(trip: trip, split: split, summary: summary, youName: youName),
  );
}

/// A picture of who owes whom, CSV and PDF of the expenses and splits, and the
/// spending story. Everything is made on this phone from what the user
/// entered, then handed to the share sheet.
class SplitExportSheet extends ConsumerStatefulWidget {
  const SplitExportSheet({super.key, required this.trip, required this.split, required this.summary, this.youName});

  final Trip trip;
  final TripSplit split;
  final SplitSummary summary;
  final String? youName;

  @override
  ConsumerState<SplitExportSheet> createState() => _SplitExportSheetState();
}

class _SplitExportSheetState extends ConsumerState<SplitExportSheet> {
  bool _busy = false;

  String get _you => widget.youName ?? shareFallbackName;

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

  Future<void> _shareImage() => _run(() async {
        final card = SettlementCard.fromSummary(
          trip: widget.trip,
          split: widget.split,
          summary: widget.summary,
          youName: widget.youName,
        );
        final bytes = await renderSettlementPng(card);
        if (!mounted) return;
        await ref.read(shareServiceProvider).shareBytes(
              fileName: exportFileName(widget.trip.title, 'settle-up', 'png'),
              bytes: bytes,
              mimeType: 'image/png',
            );
      });

  Future<void> _csv() {
        final export = buildExpenseExport(trip: widget.trip, split: widget.split, youName: _you);
        return ref.read(shareServiceProvider).shareFiles([
          (
            name: exportFileName(widget.trip.title, 'expenses', 'csv'),
            content: encodeCsv(export.expenses),
            mimeType: 'text/csv',
          ),
          (
            name: exportFileName(widget.trip.title, 'payments', 'csv'),
            content: encodeCsv(export.payments),
            mimeType: 'text/csv',
          ),
        ], text: 'Expenses for ${widget.trip.title}');
  }

  Future<void> _shareCsv() => _run(_csv);

  Future<void> _sharePdf() => _run(() async {
        final missing = await unsupportedCharacters(
          expenseReportText(trip: widget.trip, split: widget.split, youName: _you),
        );
        if (missing.isNotEmpty) {
          if (!mounted) return;
          final choice = await showDialog<PdfChoice>(
            context: context,
            builder: (_) => UnsupportedCharactersDialog(characters: missing, alternative: 'Export CSV'),
          );
          if (choice == PdfChoice.text) {
            if (!mounted) return;
            await _csv();
            return;
          }
          if (choice != PdfChoice.pdf) return;
        }
        final bytes = await buildExpensePdf(
          trip: widget.trip,
          split: widget.split,
          summary: widget.summary,
          youName: _you,
        );
        if (!mounted) return;
        await ref.read(shareServiceProvider).shareBytes(
              fileName: exportFileName(widget.trip.title, 'expenses', 'pdf'),
              bytes: bytes,
              mimeType: 'application/pdf',
            );
      });

  Future<void> _story() async {
    final story = computeStory(
      widget.trip,
      split: widget.split,
      summary: widget.summary,
      usdRates: ref.read(usdRatesProvider).value,
      youName: _you,
    );
    await showStoryShareSheet(context, story);
  }

  @override
  Widget build(BuildContext context) {
    final missing = widget.summary.missingRates;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Share and export', style: AppTextStyles.appBarTitle(color: AppTheme.textPrimary(context))),
          const SizedBox(height: 4),
          Text(
            'Made on this phone from the names and amounts you entered. UPI IDs and receipts are never included.',
            style: AppTextStyles.caption(color: AppTheme.textMuted(context, opacity: 0.7)),
          ),
          if (missing.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              'Not included in the settle-up: expenses in ${(missing.keys.toList()..sort()).join(', ')} (no exchange rate right now).',
              key: const Key('exportMissingRates'),
              style: AppTextStyles.caption(color: AppTheme.owesText(context)),
            ),
          ],
          const SizedBox(height: 12),
          _tile(
            key: 'exportImage',
            icon: LucideIcons.image,
            title: 'Share as image',
            subtitle: _busy ? 'Preparing…' : 'Who owes whom, as a picture',
            onTap: _shareImage,
          ),
          _tile(
            key: 'exportCsv',
            icon: LucideIcons.table,
            title: 'Export CSV',
            subtitle: 'Expenses and payments, for Sheets or Excel',
            onTap: _shareCsv,
          ),
          _tile(
            key: 'exportPdf',
            icon: LucideIcons.fileText,
            title: 'Export PDF',
            subtitle: 'A clean report to print or save',
            onTap: _sharePdf,
          ),
          _tile(
            key: 'exportStory',
            icon: LucideIcons.bookOpen,
            title: 'Share spending story',
            subtitle: 'Top categories, biggest expense, per-person totals',
            onTap: _story,
          ),
        ],
      ),
    );
  }

  Widget _tile({
    required String key,
    required IconData icon,
    required String title,
    required String subtitle,
    required Future<void> Function() onTap,
  }) {
    return ListTile(
      key: Key(key),
      contentPadding: EdgeInsets.zero,
      leading: Icon(icon),
      title: Text(title),
      subtitle: Text(subtitle),
      enabled: !_busy,
      onTap: _busy ? null : onTap,
    );
  }
}
