import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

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

/// The server only plans trips this long (server/src/routes/ai.routes.ts).
const plannerMaxDays = 14;

/// What the planner can be told a traveler likes.
const plannerInterests = [
  'Food',
  'Culture',
  'Nature',
  'Adventure',
  'Relaxation',
  'Shopping',
  'Nightlife',
  'Family',
];

class _Draft {
  _Draft(this.date, PlannedItem item)
      : text = TextEditingController(text: item.text),
        location = TextEditingController(text: item.location),
        priority = item.priority;
  final DateTime date;
  final TextEditingController text;
  final TextEditingController location;
  final int priority;
  bool selected = true;
  bool removed = false;
}

/// Asks the server to draft an itinerary for a trip, lets the traveler edit
/// and pick from it, and adds only the picked items. Nothing is saved until
/// "Add selected".
class TripPlannerScreen extends ConsumerStatefulWidget {
  const TripPlannerScreen({super.key, required this.trip});

  final Trip trip;

  @override
  ConsumerState<TripPlannerScreen> createState() => _TripPlannerScreenState();
}

class _TripPlannerScreenState extends ConsumerState<TripPlannerScreen> {
  late final _destination = TextEditingController(text: widget.trip.destination);
  late final _budget = TextEditingController(
    text: widget.trip.budgetAmount == null ? '' : _plainNumber(widget.trip.budgetAmount!),
  );
  late DateTime _start = calendarDayOf(widget.trip.startDate);
  late DateTime _end = _clampEnd(_start, calendarDayOf(widget.trip.endDate));
  final _interests = <String>{};
  List<_Draft>? _drafts;
  bool _planning = false;
  bool _adding = false;
  String? _error;

  static String _plainNumber(double v) => v == v.roundToDouble() ? v.toInt().toString() : v.toString();

  static DateTime _clampEnd(DateTime start, DateTime end) {
    final latest = start.add(const Duration(days: plannerMaxDays - 1));
    return end.isAfter(latest) ? latest : end;
  }

  @override
  void dispose() {
    _destination.dispose();
    _budget.dispose();
    _disposeDrafts();
    super.dispose();
  }

  void _disposeDrafts() {
    for (final d in _drafts ?? const <_Draft>[]) {
      d.text.dispose();
      d.location.dispose();
    }
  }

  Future<void> _pickDate({required bool start}) async {
    final initial = start ? _start : _end;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked == null) return;
    final day = DateTime.utc(picked.year, picked.month, picked.day);
    setState(() {
      if (start) {
        _start = day;
        if (_end.isBefore(_start)) _end = _start;
      } else {
        _end = day;
      }
    });
  }

  int get _dayCount => _end.difference(_start).inDays + 1;

  String? get _formProblem {
    if (_destination.text.trim().isEmpty) return 'Enter a destination.';
    if (_end.isBefore(_start)) return 'The end date is before the start date.';
    if (_dayCount > plannerMaxDays) {
      return 'The planner covers up to $plannerMaxDays days at a time. Shorten the dates.';
    }
    final budgetText = _budget.text.trim();
    if (budgetText.isNotEmpty && double.tryParse(budgetText) == null) return 'Budget must be a number.';
    return null;
  }

  Future<void> _plan() async {
    final problem = _formProblem;
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    setState(() {
      _planning = true;
      _error = null;
    });
    try {
      final budgetText = _budget.text.trim();
      final days = await ref.read(aiRepositoryProvider).planTrip(
            destination: _destination.text.trim(),
            startDate: _start,
            endDate: _end,
            budget: budgetText.isEmpty ? null : double.parse(budgetText),
            budgetCurrency: budgetText.isEmpty ? null : widget.trip.budgetCurrency,
            interests: _interests.toList(),
          );
      if (!mounted) return;
      if (days.isEmpty) {
        setState(() => _error = "The planner didn't suggest anything. Try again.");
        return;
      }
      _disposeDrafts();
      setState(() => _drafts = [
            for (final day in days)
              for (final item in day.items) _Draft(day.date, item),
          ]);
    } on AppException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _planning = false);
    }
  }

  List<_Draft> get _chosen => [
        for (final d in _drafts ?? const <_Draft>[])
          if (!d.removed && d.selected && d.text.text.trim().isNotEmpty) d,
      ];

  Future<void> _addSelected() async {
    final userId = ref.read(authProvider).value?.id;
    if (userId == null || _chosen.isEmpty) return;
    setState(() {
      _adding = true;
      _error = null;
    });
    try {
      await ref.read(itineraryRepositoryProvider).addItems(
        userId: userId,
        tripId: widget.trip.id,
        items: [
          for (final d in _chosen)
            (text: d.text.text.trim(), date: d.date, priority: d.priority, location: d.location.text.trim()),
        ],
      );
      final count = _chosen.length;
      unawaited(ref.read(tripsProvider(userId).notifier).refresh(afterWrite: true));
      if (!mounted) return;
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
            const SubScreenHeader(title: 'Plan with AI'),
            Expanded(child: drafts == null ? _buildForm(context) : _buildResult(context, drafts)),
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
            key: const Key('planner-error'),
            style: AppTextStyles.body(color: Theme.of(context).colorScheme.error),
          ),
        );

  Widget _buildForm(BuildContext context) {
    final fmt = DateFormat('d MMM yyyy');
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Text(
          'Tell the planner about the trip and it drafts a day-by-day plan. '
          'The destination, dates, budget and interests are sent to the server '
          'and the AI provider. You choose what to keep.',
          style: AppTextStyles.body(color: AppTheme.textPrimary(context)),
        ),
        const SizedBox(height: 20),
        AppTextField(
          controller: _destination,
          label: 'Destination',
          prefixIcon: LucideIcons.mapPin,
          maxLength: 100,
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                key: const Key('planner-start'),
                onPressed: () => _pickDate(start: true),
                child: Text('From ${fmt.format(_start)}'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: OutlinedButton(
                key: const Key('planner-end'),
                onPressed: () => _pickDate(start: false),
                child: Text('To ${fmt.format(_end)}'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        AppTextField(
          controller: _budget,
          label: 'Budget in ${widget.trip.budgetCurrency} (optional)',
          prefixIcon: LucideIcons.wallet,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
        ),
        const SizedBox(height: 16),
        Text('Interests', style: AppTextStyles.sectionTitle(color: AppTheme.textPrimary(context))),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final interest in plannerInterests)
              FilterChip(
                label: Text(interest),
                selected: _interests.contains(interest),
                onSelected: (on) => setState(() => on ? _interests.add(interest) : _interests.remove(interest)),
              ),
          ],
        ),
        const SizedBox(height: 24),
        _errorText(context),
        PrimaryButton(label: 'Draft my plan', busy: _planning, onPressed: _plan),
      ],
    );
  }

  Widget _buildResult(BuildContext context, List<_Draft> drafts) {
    final fmt = DateFormat('EEE, d MMM');
    final rows = <Widget>[];
    DateTime? lastDay;
    for (final d in drafts) {
      if (d.removed) continue;
      if (lastDay != d.date) {
        lastDay = d.date;
        rows.add(Padding(
          padding: const EdgeInsets.only(top: 16, bottom: 4),
          child: Text(fmt.format(d.date), style: AppTextStyles.sectionTitle(color: AppTheme.textPrimary(context))),
        ));
      }
      rows.add(_row(context, d));
    }
    final count = _chosen.length;
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            children: [
              Text(
                'Edit anything, untick what you do not want. Nothing is added until you tap Add.',
                style: AppTextStyles.caption(color: AppTheme.textMuted(context)),
              ),
              ...rows,
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
          child: Column(
            children: [
              _errorText(context),
              PrimaryButton(
                label: 'Add selected ($count) to ${widget.trip.title}',
                busy: _adding,
                onPressed: count == 0 ? null : _addSelected,
              ),
              TextButton(
                onPressed: _adding ? null : () => setState(() => _drafts = null),
                child: const Text('Change the trip details'),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _row(BuildContext context, _Draft d) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Checkbox(
          value: d.selected,
          onChanged: (v) => setState(() => d.selected = v ?? false),
        ),
        Expanded(
          child: Column(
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
                maxLength: 100,
                decoration: const InputDecoration(isDense: true, counterText: '', hintText: 'Place'),
                style: AppTextStyles.caption(color: AppTheme.textMuted(context)),
              ),
            ],
          ),
        ),
        IconButton(
          tooltip: 'Remove',
          icon: const Icon(LucideIcons.trash2, size: 18),
          onPressed: () => setState(() => d.removed = true),
        ),
      ],
    );
  }
}
