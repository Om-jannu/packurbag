import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../data/entry_checklist.dart';
import '../models/trip.dart';
import '../providers/auth_provider.dart';
import '../providers/repository_providers.dart';
import '../theme/app_theme.dart';
import '../widgets/sub_screen_header.dart';

/// A per-trip list of things to check before entering a country, ticked off
/// by the user. It holds prompts only: no visa data and no rules.
class EntryChecklistScreen extends ConsumerStatefulWidget {
  const EntryChecklistScreen({super.key, required this.trip});

  final Trip trip;

  @override
  ConsumerState<EntryChecklistScreen> createState() => _EntryChecklistScreenState();
}

class _EntryChecklistScreenState extends ConsumerState<EntryChecklistScreen> {
  final _controller = TextEditingController();
  List<ChecklistEntry>? _entries;

  String? get _userId => ref.read(authProvider).value?.id;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final userId = (await ref.read(authProvider.future))?.id;
    if (userId == null) return;
    final entries = await ref
        .read(entryChecklistRepositoryProvider)
        .load(userId: userId, tripId: widget.trip.id);
    if (mounted) setState(() => _entries = entries);
  }

  Future<void> _run(Future<List<ChecklistEntry>> Function(String userId) action) async {
    final userId = _userId;
    if (userId == null) return;
    final next = await action(userId);
    if (mounted) setState(() => _entries = next);
  }

  Future<void> _add() async {
    final text = _controller.text;
    if (text.trim().isEmpty) return;
    _controller.clear();
    await _run((userId) => ref
        .read(entryChecklistRepositoryProvider)
        .add(userId: userId, tripId: widget.trip.id, text: text));
  }

  Future<void> _confirmReset() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Reset checklist?'),
        content: const Text('Your own lines and ticks are removed and the standard list comes back.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Reset')),
        ],
      ),
    );
    if (ok != true) return;
    await _run((userId) => ref
        .read(entryChecklistRepositoryProvider)
        .reset(userId: userId, tripId: widget.trip.id));
  }

  @override
  Widget build(BuildContext context) {
    final entries = _entries;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            const SubScreenHeader(title: 'Entry checklist'),
            Expanded(
              child: entries == null
                  ? const Center(child: CircularProgressIndicator())
                  : ListView(
                      padding: const EdgeInsets.all(16),
                      children: [
                        Text(
                          entryChecklistDisclaimer,
                          key: const Key('checklistDisclaimer'),
                          style: AppTextStyles.caption(color: AppTheme.textMuted(context)),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${entries.where((e) => e.done).length} of ${entries.length} done. Saved on this phone only.',
                          style: AppTextStyles.caption(color: AppTheme.textMuted(context)),
                        ),
                        const SizedBox(height: 12),
                        for (final entry in entries)
                          Dismissible(
                            key: ValueKey(entry.id),
                            direction: DismissDirection.endToStart,
                            background: Container(
                              color: AppTheme.coral.withValues(alpha: 0.15),
                              alignment: Alignment.centerRight,
                              padding: const EdgeInsets.only(right: 16),
                              child: const Icon(LucideIcons.trash2, color: AppTheme.coral),
                            ),
                            onDismissed: (_) => _run((userId) => ref
                                .read(entryChecklistRepositoryProvider)
                                .remove(userId: userId, tripId: widget.trip.id, entryId: entry.id)),
                            child: CheckboxListTile(
                              key: Key('item_${entry.id}'),
                              value: entry.done,
                              controlAffinity: ListTileControlAffinity.leading,
                              contentPadding: EdgeInsets.zero,
                              title: Text(
                                entry.text,
                                style: AppTextStyles.body(color: AppTheme.textPrimary(context)).copyWith(
                                  decoration: entry.done ? TextDecoration.lineThrough : null,
                                ),
                              ),
                              onChanged: (value) => _run((userId) => ref
                                  .read(entryChecklistRepositoryProvider)
                                  .setDone(
                                    userId: userId,
                                    tripId: widget.trip.id,
                                    entryId: entry.id,
                                    done: value ?? false,
                                  )),
                            ),
                          ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                key: const Key('addChecklistField'),
                                controller: _controller,
                                maxLength: 120,
                                textInputAction: TextInputAction.done,
                                onSubmitted: (_) => _add(),
                                decoration: const InputDecoration(
                                  hintText: 'Add your own item',
                                  counterText: '',
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            IconButton.filled(
                              key: const Key('addChecklistButton'),
                              tooltip: 'Add item',
                              onPressed: _add,
                              icon: const Icon(LucideIcons.plus),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton.icon(
                            key: const Key('resetChecklist'),
                            onPressed: _confirmReset,
                            icon: const Icon(LucideIcons.rotateCcw, size: 16),
                            label: const Text('Reset to standard list'),
                          ),
                        ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
