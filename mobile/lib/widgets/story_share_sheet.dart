import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../components/sheet_messenger.dart';
import '../providers/repository_providers.dart';
import '../theme/app_theme.dart';
import '../utils/expense_export.dart';
import '../utils/expense_story.dart';
import '../utils/itinerary_pdf.dart';
import 'unsupported_characters_dialog.dart';

/// Opens the "Share spending story" sheet for [story].
Future<void> showStoryShareSheet(BuildContext context, ExpenseStory story) {
  return showFormSheet<void>(context, builder: (_) => StoryShareSheet(story: story));
}

/// Shares the spending story as text or as a one-page PDF. It holds only the
/// trip's title, categories, expense titles, names the user typed and amounts.
class StoryShareSheet extends ConsumerStatefulWidget {
  const StoryShareSheet({super.key, required this.story});

  final ExpenseStory story;

  @override
  ConsumerState<StoryShareSheet> createState() => _StoryShareSheetState();
}

class _StoryShareSheetState extends ConsumerState<StoryShareSheet> {
  bool _busy = false;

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

  Future<void> _shareText() => _run(
        () => ref.read(shareServiceProvider).shareText(storyText(widget.story), subject: widget.story.title),
      );

  Future<void> _sharePdf() => _run(() async {
        final missing = await unsupportedCharacters(storyText(widget.story));
        if (missing.isNotEmpty) {
          if (!mounted) return;
          final choice = await showDialog<PdfChoice>(
            context: context,
            builder: (_) => UnsupportedCharactersDialog(characters: missing),
          );
          if (choice == PdfChoice.text) {
            if (!mounted) return;
            await ref.read(shareServiceProvider).shareText(storyText(widget.story), subject: widget.story.title);
            return;
          }
          if (choice != PdfChoice.pdf) return;
        }
        final bytes = await buildStoryPdf(widget.story);
        if (!mounted) return;
        await ref.read(shareServiceProvider).shareBytes(
              fileName: exportFileName(widget.story.title, 'spending-story', 'pdf'),
              bytes: bytes,
              mimeType: 'application/pdf',
            );
      });

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Share spending story', style: AppTextStyles.appBarTitle(color: AppTheme.textPrimary(context))),
          const SizedBox(height: 4),
          Text(
            'Top categories, biggest expense and totals, worked out on this phone.',
            style: AppTextStyles.caption(color: AppTheme.textMuted(context, opacity: 0.7)),
          ),
          const SizedBox(height: 12),
          ListTile(
            key: const Key('storyText'),
            contentPadding: EdgeInsets.zero,
            leading: const Icon(LucideIcons.share2),
            title: const Text('Share as text'),
            subtitle: const Text('WhatsApp, email, notes or any app'),
            enabled: !_busy,
            onTap: _busy ? null : _shareText,
          ),
          ListTile(
            key: const Key('storyPdf'),
            contentPadding: EdgeInsets.zero,
            leading: const Icon(LucideIcons.fileText),
            title: const Text('Share as PDF'),
            subtitle: Text(_busy ? 'Preparing…' : 'A clean page to print or save'),
            enabled: !_busy,
            onTap: _busy ? null : _sharePdf,
          ),
        ],
      ),
    );
  }
}
