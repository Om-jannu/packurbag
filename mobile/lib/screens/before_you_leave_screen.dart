import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../data/leave_checklist.dart';
import '../models/trip.dart';
import '../providers/auth_provider.dart';
import '../providers/repository_providers.dart';
import '../theme/app_theme.dart';
import '../widgets/sub_screen_header.dart';

/// A per-trip list of things to do before leaving home, ticked off by the
/// user. It starts from a template the user picks and is saved on this phone.
class BeforeYouLeaveScreen extends ConsumerStatefulWidget {
  const BeforeYouLeaveScreen({super.key, required this.trip});

  final Trip trip;

  @override
  ConsumerState<BeforeYouLeaveScreen> createState() => _BeforeYouLeaveScreenState();
}

class _BeforeYouLeaveScreenState extends ConsumerState<BeforeYouLeaveScreen> {
  final _controller = TextEditingController();
  bool _loaded = false;
  LeaveChecklist? _list;

  String? get _userId => ref.read(authProvider).value?.id;
  LeaveChecklistRepository get _repo => ref.read(leaveChecklistRepositoryProvider);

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
    final list = await _repo.load(userId: userId, tripId: widget.trip.id);
    if (mounted) {
      setState(() {
        _list = list;
        _loaded = true;
      });
    }
  }

  Future<void> _run(Future<LeaveChecklist?> Function(String userId) action) async {
    final userId = _userId;
    if (userId == null) return;
    final next = await action(userId);
    if (mounted && next != null) setState(() => _list = next);
  }

  Future<void> _add() async {
    final text = _controller.text;
    if (text.trim().isEmpty) return;
    _controller.clear();
    await _run((userId) => _repo.add(userId: userId, tripId: widget.trip.id, text: text));
  }

  Future<void> _confirmReset() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Reset to template?'),
        content: const Text('Your own lines and ticks are removed and the template list comes back.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Reset')),
        ],
      ),
    );
    if (ok != true) return;
    await _run((userId) => _repo.reset(userId: userId, tripId: widget.trip.id));
  }

  @override
  Widget build(BuildContext context) {
    final list = _list;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            const SubScreenHeader(title: 'Before you leave'),
            Expanded(
              child: !_loaded
                  ? const Center(child: CircularProgressIndicator())
                  : list == null
                      ? _picker(context)
                      : _checklist(context, list),
            ),
          ],
        ),
      ),
    );
  }

  Widget _picker(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          'Pick a starting list for ${widget.trip.title}. You can add your own lines afterwards.',
          style: AppTextStyles.body(color: AppTheme.textPrimary(context)),
        ),
        const SizedBox(height: 12),
        for (final template in LeaveTemplate.values) ...[
          Material(
            color: Colors.transparent,
            child: InkWell(
              key: Key('template_${template.name}'),
              borderRadius: BorderRadius.circular(AppTheme.radiusLg),
              onTap: () => _run(
                (userId) => _repo.choose(userId: userId, tripId: widget.trip.id, template: template),
              ),
              child: Ink(
                decoration: AppTheme.flatCard(context),
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(template.label, style: AppTextStyles.bodyBold(color: AppTheme.textPrimary(context))),
                          const SizedBox(height: 2),
                          Text(
                            template.description,
                            style: AppTextStyles.caption(color: AppTheme.textMuted(context)),
                          ),
                        ],
                      ),
                    ),
                    Icon(LucideIcons.chevronRight, size: 18, color: AppTheme.textMuted(context, opacity: 0.3)),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
        ],
      ],
    );
  }

  Widget _checklist(BuildContext context, LeaveChecklist list) {
    final entries = list.entries;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          '${entries.where((e) => e.done).length} of ${entries.length} done. Saved on this phone only.',
          key: const Key('leaveProgress'),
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
            onDismissed: (_) => _run(
              (userId) => _repo.remove(userId: userId, tripId: widget.trip.id, entryId: entry.id),
            ),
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
              onChanged: (value) => _run(
                (userId) => _repo.setDone(
                  userId: userId,
                  tripId: widget.trip.id,
                  entryId: entry.id,
                  done: value ?? false,
                ),
              ),
            ),
          ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: TextField(
                key: const Key('addLeaveField'),
                controller: _controller,
                maxLength: leaveChecklistMaxLength,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _add(),
                decoration: const InputDecoration(hintText: 'Add your own item', counterText: ''),
              ),
            ),
            const SizedBox(width: 8),
            IconButton.filled(
              key: const Key('addLeaveButton'),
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
            key: const Key('resetLeave'),
            onPressed: _confirmReset,
            icon: const Icon(LucideIcons.rotateCcw, size: 16),
            label: const Text('Reset to template'),
          ),
        ),
      ],
    );
  }
}
