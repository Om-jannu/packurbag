import 'dart:io';

import 'package:csv/csv.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../data/app_exception.dart';
import '../data/local_vault.dart';
import '../data/packing_templates.dart';
import '../data/split_models.dart';
import '../data/trip_edits.dart';
import '../models/expense.dart';
import '../models/itinerary_item.dart';
import '../models/packing_item.dart';
import '../models/travel_document.dart';
import '../models/trip.dart';
import '../providers/auth_provider.dart';
import '../providers/currency_providers.dart';
import '../providers/documents_providers.dart';
import '../providers/expense_receipts_providers.dart';
import '../providers/repository_providers.dart';
import '../providers/split_providers.dart';
import '../providers/trip_providers.dart';
import '../theme/app_theme.dart';
import '../utils.dart';
import '../utils/maps_link.dart';
import '../widgets/category_color.dart';
import '../widgets/attachment_kind.dart';
import '../widgets/document_form_sheet.dart';
import '../widgets/empty_state.dart';
import '../widgets/expense_form_sheet.dart';
import '../widgets/trips_freshness_chip.dart';
import '../widgets/itinerary_item_form_sheet.dart';
import '../widgets/list_row_shimmer.dart';
import '../widgets/attachment_thumbnail.dart';
import '../widgets/packing_item_form_sheet.dart';
import '../widgets/packing_suggestions_card.dart';
import '../widgets/photo_viewer_page.dart';
import '../widgets/priority_badge.dart';
import '../widgets/share_itinerary_sheet.dart';
import '../widgets/trip_form_sheet.dart';

class TripDetailScreen extends ConsumerStatefulWidget {
  const TripDetailScreen({super.key, required this.trip});

  final Trip trip;

  @override
  ConsumerState<TripDetailScreen> createState() => _TripDetailScreenState();
}

class _TripDetailScreenState extends ConsumerState<TripDetailScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
    _tabController.addListener(() {
      if (!_tabController.indexIsChanging) setState(() {});
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  void _addForCurrentTab(BuildContext context, String userId, Trip trip) {
    switch (_tabController.index) {
      case 0:
        showItineraryItemFormSheet(context, userId: userId, tripId: trip.id);
      case 1:
        showPackingItemFormSheet(context, userId: userId, tripId: trip.id);
      case 2:
        showExpenseFormSheet(
          context,
          userId: userId,
          tripId: trip.id,
          defaultCurrency: trip.budgetCurrency,
        );
      case 3:
        showDocumentFormSheet(context, userId: userId, tripId: trip.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final userId = ref.watch(authProvider).value?.id;
    // Re-read the latest version of this trip so edits made elsewhere show
    // up without re-navigating.
    final tripsAsync = userId == null ? null : ref.watch(tripsProvider(userId));
    final liveTrip =
        tripsAsync?.value?.firstWhere(
          (t) => t.id == widget.trip.id,
          orElse: () => widget.trip,
        ) ??
        widget.trip;
    final color = parseCategoryColor(liveTrip.coverColor);

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Container(
              color: color.withValues(alpha: 0.15),
              padding: const EdgeInsets.fromLTRB(4, 8, 12, 12),
              child: Row(
                children: [
                  IconButton(
                    icon: Icon(
                      LucideIcons.arrowLeft,
                      color: AppTheme.textPrimary(context),
                    ),
                    onPressed: () => Navigator.of(context).maybePop(),
                  ),
                  Expanded(
                    child: Text(
                      liveTrip.title,
                      style: AppTextStyles.appBarTitle(
                        color: AppTheme.textPrimary(context),
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (userId != null)
                    IconButton(
                      icon: Icon(
                        LucideIcons.pencil,
                        color: AppTheme.textPrimary(context),
                      ),
                      tooltip: 'Edit trip',
                      onPressed: () => showTripFormSheet(
                        context,
                        userId: userId,
                        tripToEdit: liveTrip,
                      ),
                    ),
                  PopupMenuButton<String>(
                    key: const Key('tripMenu'),
                    tooltip: 'More',
                    icon: Icon(
                      LucideIcons.ellipsisVertical,
                      color: AppTheme.textPrimary(context),
                    ),
                    onSelected: (value) {
                      switch (value) {
                        case 'recap':
                          context.push('/trips/recap', extra: liveTrip);
                        case 'checklist':
                          context.push('/trips/checklist', extra: liveTrip);
                        case 'split':
                          context.push('/trips/split', extra: liveTrip);
                        case 'leave':
                          context.push('/trips/before-you-leave', extra: liveTrip);
                        case 'zone':
                          context.push('/trips/time-zone', extra: liveTrip);
                      }
                    },
                    itemBuilder: (context) => const [
                      PopupMenuItem(value: 'recap', child: Text('Trip recap')),
                      PopupMenuItem(value: 'checklist', child: Text('Entry checklist')),
                      PopupMenuItem(value: 'split', child: Text('Split expenses')),
                      PopupMenuItem(value: 'leave', child: Text('Before you leave')),
                      PopupMenuItem(value: 'zone', child: Text('Time zone & jet lag')),
                    ],
                  ),
                ],
              ),
            ),
            if (userId != null) TripsFreshnessChip(userId: userId),
            Container(
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(color: AppTheme.borderMuted(context)),
                ),
              ),
              child: TabBar(
                controller: _tabController,
                indicatorColor: color,
                indicatorSize: TabBarIndicatorSize.tab,
                dividerColor: Colors.transparent,
                labelColor: color,
                unselectedLabelColor: AppTheme.textMuted(context, opacity: 0.4),
                labelStyle: AppTextStyles.label(weight: FontWeight.w700),
                unselectedLabelStyle: AppTextStyles.label(
                  weight: FontWeight.w700,
                ),
                tabs: const [
                  Tab(text: 'Itinerary'),
                  Tab(text: 'Packing'),
                  Tab(text: 'Budget'),
                  Tab(text: 'Documents'),
                ],
              ),
            ),
            Expanded(
              child: userId == null
                  ? const SizedBox.shrink()
                  : TabBarView(
                      controller: _tabController,
                      children: [
                        _ItineraryTab(
                          userId: userId,
                          trip: liveTrip,
                          color: color,
                        ),
                        _PackingTab(
                          userId: userId,
                          trip: liveTrip,
                          color: color,
                        ),
                        _BudgetTab(
                          userId: userId,
                          trip: liveTrip,
                          color: color,
                        ),
                        _DocumentsTab(
                          userId: userId,
                          trip: liveTrip,
                          color: color,
                        ),
                      ],
                    ),
            ),
          ],
        ),
      ),
      floatingActionButton: userId == null
          ? null
          : FloatingActionButton(
              backgroundColor: color,
              shape: const CircleBorder(),
              onPressed: () => _addForCurrentTab(context, userId, liveTrip),
              child: const Icon(LucideIcons.plus),
            ),
    );
  }
}

/// A plain filled dot/dash toggle — replaces Material's `Checkbox` (which
/// always renders a checkmark glyph) with the design reference's exact
/// look: an outlined circle/rounded-square that fills solid with a small
/// centered white dot when checked, no checkmark icon at all.
class _DotToggle extends StatelessWidget {
  const _DotToggle({
    required this.value,
    required this.color,
    required this.onChanged,
    this.shape = BoxShape.circle,
  });

  final bool value;
  final Color color;
  final BoxShape shape;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => onChanged(!value),
      child: Container(
        width: 22,
        height: 22,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: shape,
          borderRadius: shape == BoxShape.rectangle
              ? BorderRadius.circular(6)
              : null,
          color: value ? color : Colors.transparent,
          border: value
              ? null
              : Border.all(
                  color: AppTheme.textMuted(context, opacity: 0.3),
                  width: 2,
                ),
        ),
        child: value
            ? Container(
                width: 7,
                height: 7,
                decoration: const BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                ),
              )
            : null,
      ),
    );
  }
}

class _ItineraryTab extends ConsumerWidget {
  const _ItineraryTab({
    required this.userId,
    required this.trip,
    required this.color,
  });

  final String userId;
  final Trip trip;
  final Color color;

  Future<void> _toggleCompleted(
    BuildContext context,
    WidgetRef ref,
    ItineraryItem item,
    bool completed,
  ) async {
    try {
      await ref
          .read(itineraryRepositoryProvider)
          .setCompleted(
            userId: userId,
            tripId: trip.id,
            itemId: item.id,
            completed: completed,
          );
      if (!context.mounted) return;
      ref.read(tripsProvider(userId).notifier).updateTripLocally(
            trip.id,
            (t) => updateItineraryItem(
              t,
              item.id,
              (i) => i.copyWith(completed: completed),
            ),
          );
    } on AppException catch (error) {
      // The checkbox snaps back to the saved state; say why.
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(saveErrorMessage(error))));
      }
    }
  }

  Future<void> _openInMaps(BuildContext context, ItineraryItem item) async {
    final opened = await openPlace(item.location, trip.destination);
    if (!opened && context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('No maps app found')));
    }
  }

  Widget _aiActions(BuildContext context) {
    return Wrap(
      alignment: WrapAlignment.center,
      children: [
        TextButton.icon(
          onPressed: () => context.push('/ai-planner', extra: trip),
          icon: const Icon(LucideIcons.sparkles, size: 18),
          label: const Text('Plan with AI'),
        ),
        TextButton.icon(
          onPressed: () => context.push('/booking-import', extra: trip),
          icon: const Icon(LucideIcons.ticket, size: 18),
          label: const Text('Import booking'),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (trip.itinerary.isEmpty) {
      return EmptyState(
        icon: LucideIcons.listChecks,
        title: 'No itinerary items yet',
        message: 'Tap the + button to plan your first activity.',
        action: _aiActions(context),
      );
    }

    final grouped = <String, List<ItineraryItem>>{};
    for (final item in trip.itinerary) {
      // The stored date is the calendar day itself; toLocal() would move
      // it to a neighbouring day outside UTC.
      final day = calendarDayOf(item.date);
      final key = DateFormat('yyyy-MM-dd').format(day);
      grouped.putIfAbsent(key, () => []).add(item);
    }
    final dateKeys = grouped.keys.toList()..sort();

    return Column(
      children: [
        Align(
          alignment: Alignment.centerRight,
          child: Padding(
            padding: const EdgeInsets.only(right: 8, top: 4),
            child: Wrap(
              alignment: WrapAlignment.end,
              children: [
                _aiActions(context),
                TextButton.icon(
                  onPressed: () => showShareItinerarySheet(context, trip),
                  icon: const Icon(LucideIcons.share2, size: 18),
                  label: const Text('Share itinerary'),
                ),
              ],
            ),
          ),
        ),
        Expanded(child: _buildList(context, ref, grouped, dateKeys)),
      ],
    );
  }

  Widget _buildList(
    BuildContext context,
    WidgetRef ref,
    Map<String, List<ItineraryItem>> grouped,
    List<String> dateKeys,
  ) {
    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 96),
      itemCount: dateKeys.length,
      itemBuilder: (context, index) {
        final dateKey = dateKeys[index];
        final items = grouped[dateKey]!;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
              child: Text(
                DateFormat('EEEE, d MMMM').format(DateTime.parse(dateKey)),
                style: AppTextStyles.label(
                  weight: FontWeight.w700,
                  color: AppTheme.textMuted(context, opacity: 0.5),
                ),
              ),
            ),
            for (final item in items)
              ListTile(
                onTap: () => showItineraryItemFormSheet(
                  context,
                  userId: userId,
                  tripId: trip.id,
                  itemToEdit: item,
                ),
                leading: _DotToggle(
                  value: item.completed,
                  color: color,
                  shape: BoxShape.circle,
                  onChanged: (value) =>
                      _toggleCompleted(context, ref, item, value),
                ),
                title: Text(
                  item.text,
                  style:
                      AppTextStyles.body(
                        weight: FontWeight.w600,
                        color: item.completed
                            ? AppTheme.textMuted(context, opacity: 0.4)
                            : AppTheme.textPrimary(context),
                      ).copyWith(
                        decoration: item.completed
                            ? TextDecoration.lineThrough
                            : null,
                      ),
                ),
                subtitle: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    PriorityBadge(priority: item.priority, compact: true),
                    if (item.location.isNotEmpty) ...[
                      const SizedBox(width: 8),
                      Flexible(
                        child: InkWell(
                          onTap: () => _openInMaps(context, item),
                          borderRadius: BorderRadius.circular(6),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  LucideIcons.mapPin,
                                  size: 14,
                                  color: color,
                                ),
                                const SizedBox(width: 2),
                                Flexible(
                                  child: Text(
                                    item.location,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppTextStyles.caption(
                                      color: AppTheme.textMuted(
                                        context,
                                        opacity: 0.7,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}

class _PackingTab extends ConsumerStatefulWidget {
  const _PackingTab({
    required this.userId,
    required this.trip,
    required this.color,
  });

  final String userId;
  final Trip trip;
  final Color color;

  @override
  ConsumerState<_PackingTab> createState() => _PackingTabState();
}

class _PackingTabState extends ConsumerState<_PackingTab> {
  // Which templates currently have an addItems request in flight — guards
  // against a rapid double-tap on the same chip firing the request twice
  // (each call would independently compute the same "missing" items against
  // the same stale trip.packingItems snapshot) before the first one lands
  // and the tab rebuilds with the now-updated list.
  final Set<String> _applyingTemplates = {};

  Future<void> _applyTemplate(String templateName) async {
    final existing = widget.trip.packingItems
        .map((i) => i.text.trim().toLowerCase())
        .toSet();
    final newItems = packingTemplates[templateName]!
        .where((item) => !existing.contains(item.$1.trim().toLowerCase()))
        .toList();

    if (newItems.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Those items are already on your list')),
        );
      }
      return;
    }

    setState(() => _applyingTemplates.add(templateName));
    try {
      await ref
          .read(packingRepositoryProvider)
          .addItems(userId: widget.userId, tripId: widget.trip.id, items: newItems);
      if (!mounted) return;
      // The add returns no items, so fetch them in the background.
      ref.read(tripsProvider(widget.userId).notifier).refresh(afterWrite: true);
    } on AppException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(saveErrorMessage(error))));
      }
    } finally {
      if (mounted) setState(() => _applyingTemplates.remove(templateName));
    }
  }

  Future<void> _togglePacked(PackingItem item, bool packed) async {
    try {
      await ref
          .read(packingRepositoryProvider)
          .setPacked(
            userId: widget.userId,
            tripId: widget.trip.id,
            itemId: item.id,
            packed: packed,
          );
      if (!mounted) return;
      ref.read(tripsProvider(widget.userId).notifier).updateTripLocally(
            widget.trip.id,
            (t) => updatePackingItem(t, item.id, (i) => i.copyWith(packed: packed)),
          );
    } on AppException catch (error) {
      // The checkbox snaps back to the saved state; say why.
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(saveErrorMessage(error))));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final trip = widget.trip;
    final color = widget.color;
    final grouped = <String, List<PackingItem>>{};
    for (final item in trip.packingItems) {
      grouped.putIfAbsent(item.category, () => []).add(item);
    }
    final packedCount = trip.packingItems.where((i) => i.packed).length;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              PackingSuggestionsCard(userId: widget.userId, trip: trip),
              Text(
                'Quick-apply a template',
                style: AppTextStyles.label(
                  weight: FontWeight.w700,
                  color: AppTheme.textMuted(context, opacity: 0.5),
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: packingTemplates.keys.map((name) {
                  final isApplying = _applyingTemplates.contains(name);
                  return ActionChip(
                    label: Text(name),
                    labelStyle: AppTextStyles.label(
                      weight: FontWeight.w600,
                      color: AppTheme.textPrimary(context),
                    ),
                    backgroundColor: AppTheme.surfaceInput(context),
                    side: BorderSide.none,
                    shape: const StadiumBorder(),
                    elevation: 0,
                    pressElevation: 0,
                    onPressed: isApplying ? null : () => _applyTemplate(name),
                  );
                }).toList(),
              ),
              if (trip.packingItems.isNotEmpty) ...[
                const SizedBox(height: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: LinearProgressIndicator(
                    value: packedCount / trip.packingItems.length,
                    minHeight: 6,
                    color: color,
                    backgroundColor: color.withValues(alpha: 0.15),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '$packedCount of ${trip.packingItems.length} packed',
                  style: AppTextStyles.caption(
                    color: AppTheme.textMuted(context, opacity: 0.5),
                  ),
                ),
              ],
            ],
          ),
        ),
        Expanded(
          child: trip.packingItems.isEmpty
              ? const EmptyState(
                  icon: LucideIcons.luggage,
                  title: 'Nothing on your packing list yet',
                  message: 'Apply a template above or tap + to add items.',
                )
              : ListView(
                  padding: const EdgeInsets.only(bottom: 96),
                  children: [
                    for (final entry in grouped.entries) ...[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                        child: Text(
                          entry.key,
                          style: AppTextStyles.label(
                            weight: FontWeight.w700,
                            color: AppTheme.textMuted(context, opacity: 0.4),
                          ),
                        ),
                      ),
                      for (final item in entry.value)
                        ListTile(
                          onTap: () => showPackingItemFormSheet(
                            context,
                            userId: widget.userId,
                            tripId: trip.id,
                            itemToEdit: item,
                          ),
                          leading: _DotToggle(
                            value: item.packed,
                            color: color,
                            shape: BoxShape.rectangle,
                            onChanged: (value) =>
                                _togglePacked(item, value),
                          ),
                          title: Text(
                            item.text,
                            style:
                                AppTextStyles.body(
                                  weight: FontWeight.w600,
                                  color: item.packed
                                      ? AppTheme.textMuted(
                                          context,
                                          opacity: 0.4,
                                        )
                                      : AppTheme.textPrimary(context),
                                ).copyWith(
                                  decoration: item.packed
                                      ? TextDecoration.lineThrough
                                      : null,
                                ),
                          ),
                        ),
                    ],
                  ],
                ),
        ),
      ],
    );
  }
}

class _BudgetTab extends ConsumerWidget {
  const _BudgetTab({
    required this.userId,
    required this.trip,
    required this.color,
  });

  final String userId;
  final Trip trip;
  final Color color;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ratesAsync = ref.watch(usdRatesProvider);

    // Expenses are already available synchronously — only the conversion
    // rates are async. So there's no loading placeholder: show the total of
    // the expenses already in the budget currency at once, name the other
    // currencies as "Converting…", then re-render once rates arrive. If
    // rates fail, those currencies are named as not included rather than
    // added unconverted, which would mix currencies in one total.
    return ratesAsync.when(
      loading: () => _buildBody(context, ref, const {}, ratesLoading: true),
      error: (error, _) => _buildBody(context, ref, const {}, ratesLoading: false),
      data: (rates) => _buildBody(context, ref, rates, ratesLoading: false),
    );
  }

  Widget _buildBody(
    BuildContext context,
    WidgetRef ref,
    Map<String, double> rates, {
    required bool ratesLoading,
  }) {
    final sum = ref.read(currencyRepositoryProvider).sumIn(
          currency: trip.budgetCurrency,
          expenses: trip.expenses,
          usdBaseRates: rates,
        );
    final totalInBudgetCurrency = sum.total;
    final unconverted = (sum.unconverted.toList()..sort()).join(', ');
    final notIncludedNote = unconverted.isEmpty ? null : _notIncludedNote(unconverted);
    final budget = trip.budgetAmount;
    final remaining = budget == null ? null : budget - totalInBudgetCurrency;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
      children: [
        Container(
          decoration: AppTheme.flatCard(
            context,
            color: color.withValues(alpha: 0.15),
          ),
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Spent so far',
                style: AppTextStyles.label(
                  weight: FontWeight.w700,
                  color: AppTheme.textMuted(context, opacity: 0.5),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '${totalInBudgetCurrency.toStringAsFixed(2)} ${trip.budgetCurrency}',
                style: AppTextStyles.appBarTitle(
                  color: AppTheme.textPrimary(context),
                ),
              ),
              if (notIncludedNote != null) ...[
                const SizedBox(height: 4),
                Text(
                  ratesLoading ? 'Converting expenses in $unconverted…' : notIncludedNote,
                  style: AppTextStyles.caption(
                    color: AppTheme.textMuted(context, opacity: 0.5),
                  ),
                ),
              ],
              if (budget != null) ...[
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: LinearProgressIndicator(
                    value: (totalInBudgetCurrency / budget).clamp(0, 1),
                    minHeight: 6,
                    color: (remaining ?? 0) < 0
                        ? Theme.of(context).colorScheme.error
                        : color,
                    backgroundColor: color.withValues(alpha: 0.15),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  remaining != null && remaining < 0
                      ? '${(-remaining).toStringAsFixed(2)} ${trip.budgetCurrency} over budget'
                      : '${remaining?.toStringAsFixed(2)} ${trip.budgetCurrency} remaining of ${budget.toStringAsFixed(0)}',
                  style: AppTextStyles.caption(
                    color: AppTheme.textMuted(context, opacity: 0.5),
                  ),
                ),
              ],
            ],
          ),
        ),
        if (trip.expenses.isNotEmpty) ...[
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _exportCsv(context),
                  icon: const Icon(LucideIcons.download, size: 16),
                  label: const Text('Export CSV'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _shareSummary(
                    totalInBudgetCurrency,
                    remaining,
                    notIncludedNote,
                  ),
                  icon: const Icon(LucideIcons.share2, size: 16),
                  label: const Text('Share'),
                ),
              ),
            ],
          ),
        ],
        const SizedBox(height: 12),
        _SplitCard(userId: userId, trip: trip),
        const SizedBox(height: 16),
        if (trip.expenses.isEmpty)
          const Padding(
            padding: EdgeInsets.only(top: 32),
            child: EmptyState(
              icon: LucideIcons.receipt,
              title: 'No expenses logged yet',
              message: 'Tap + to log your first expense.',
            ),
          )
        else
          for (final expense in [
            ...trip.expenses,
          ]..sort((a, b) => b.date.compareTo(a.date)))
            _ExpenseTile(
              userId: userId,
              tripId: trip.id,
              expense: expense,
              onTap: () => showExpenseFormSheet(
                context,
                userId: userId,
                tripId: trip.id,
                defaultCurrency: trip.budgetCurrency,
                expenseToEdit: expense,
              ),
              onDelete: () =>
                  _deleteExpense(context, ref, userId, trip.id, expense.id),
            ),
      ],
    );
  }

  Future<void> _exportCsv(BuildContext context) async {
    try {
      final rows = <List<dynamic>>[
        ['Date', 'Title', 'Category', 'Amount', 'Currency'],
        for (final expense in [
          ...trip.expenses,
        ]..sort((a, b) => a.date.compareTo(b.date)))
          [
            DateFormat('yyyy-MM-dd').format(expense.date),
            expense.title,
            expense.category,
            expense.amount,
            expense.currency,
          ],
      ];
      final tempDir = await getTemporaryDirectory();
      final safeTitle = trip.title.replaceAll(RegExp(r'[^A-Za-z0-9 _-]'), '_');
      final file = File('${tempDir.path}/${safeTitle}_budget.csv');
      await file.writeAsString(csv.encode(rows));
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path)],
          text: 'Budget export for ${trip.title}',
        ),
      );
    } catch (_) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not export budget CSV.')),
      );
    }
  }

  static String _notIncludedNote(String currencies) =>
      'Not included: expenses in $currencies (exchange rate unavailable)';

  Future<void> _shareSummary(
    double totalInBudgetCurrency,
    double? remaining,
    String? notIncludedNote,
  ) async {
    final buffer = StringBuffer()
      ..writeln(trip.title)
      ..writeln(
        'Spent: ${totalInBudgetCurrency.toStringAsFixed(2)} ${trip.budgetCurrency}',
      );
    if (notIncludedNote != null) buffer.writeln(notIncludedNote);
    if (trip.budgetAmount != null) {
      buffer.writeln(
        'Budget: ${trip.budgetAmount!.toStringAsFixed(2)} ${trip.budgetCurrency}',
      );
      buffer.writeln(
        remaining != null && remaining < 0
            ? 'Over budget by: ${(-remaining).toStringAsFixed(2)} ${trip.budgetCurrency}'
            : 'Remaining: ${remaining?.toStringAsFixed(2)} ${trip.budgetCurrency}',
      );
    }
    buffer.writeln();
    for (final expense in [
      ...trip.expenses,
    ]..sort((a, b) => a.date.compareTo(b.date))) {
      buffer.writeln(
        '${DateFormat('d MMM').format(expense.date)} · ${expense.title} · '
        '${expense.amount.toStringAsFixed(2)} ${expense.currency}',
      );
    }
    await SharePlus.instance.share(ShareParams(text: buffer.toString()));
  }

  Future<void> _deleteExpense(
    BuildContext context,
    WidgetRef ref,
    String userId,
    String tripId,
    String expenseId,
  ) async {
    try {
      await ref
          .read(expenseRepositoryProvider)
          .deleteExpense(userId: userId, tripId: tripId, expenseId: expenseId);
      await ref
          .read(expenseReceiptsRepositoryProvider)
          .deleteReceiptPhotos(userId: userId, expenseId: expenseId);
      if (!context.mounted) return;
      ref.read(tripsProvider(userId).notifier).updateTripLocally(
            tripId,
            (t) => removeExpense(t, expenseId),
          );
      ref.invalidate(
        expenseReceiptsProvider((userId: userId, expenseId: expenseId)),
      );
      await ref.read(splitRepositoryProvider).clearSplit(
            userId: userId,
            tripId: tripId,
            expenseId: expenseId,
          );
      ref.invalidate(tripSplitProvider((userId: userId, tripId: tripId)));
    } on AppException catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(saveErrorMessage(error))));
      }
    }
  }
}


/// "Split with friends" on the Budget tab: the people on this trip and a
/// button to the settle-up screen. Local only.
class _SplitCard extends ConsumerWidget {
  const _SplitCard({required this.userId, required this.trip});

  final String userId;
  final Trip trip;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final split = ref.watch(tripSplitProvider((userId: userId, tripId: trip.id))).value;
    final people = split?.people.length ?? 0;
    return Container(
      key: const Key('splitCard'),
      decoration: AppTheme.flatCard(context, radius: AppTheme.radiusMd),
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          Icon(LucideIcons.users, color: AppTheme.textMuted(context, opacity: 0.6)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Split with friends',
                  style: AppTextStyles.bodyBold(color: AppTheme.textPrimary(context)),
                ),
                Text(
                  people == 0
                      ? 'Add the people you travel with. Saved on this phone only.'
                      : '$people ${people == 1 ? 'person' : 'people'}',
                  style: AppTextStyles.caption(color: AppTheme.textMuted(context, opacity: 0.6)),
                ),
              ],
            ),
          ),
          TextButton(
            key: const Key('settleUp'),
            onPressed: () => context.push('/trips/split', extra: trip),
            child: Text(people == 0 ? 'Set up' : 'Settle up'),
          ),
        ],
      ),
    );
  }
}

class _ExpenseTile extends ConsumerWidget {
  const _ExpenseTile({
    required this.userId,
    required this.tripId,
    required this.expense,
    required this.onTap,
    required this.onDelete,
  });
  final String userId;
  final String tripId;
  final Expense expense;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  void _openReceipt(BuildContext context, List<String> photos, int index) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => PhotoViewerPage(
          imagePaths: photos,
          initialIndex: index,
          title: expense.title,
        ),
      ),
    );
  }

  Future<void> _confirmDelete(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete expense?'),
        content: Text('"${expense.title}" will be deleted.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(
              'Delete',
              style: TextStyle(
                color: Theme.of(dialogContext).colorScheme.error,
              ),
            ),
          ),
        ],
      ),
    );
    if (confirmed == true) onDelete();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final receiptsAsync = ref.watch(
      expenseReceiptsProvider((userId: userId, expenseId: expense.id)),
    );
    final photos = receiptsAsync.value ?? const <String>[];
    final split = ref.watch(tripSplitProvider((userId: userId, tripId: tripId))).value;
    final splitLine = split == null ? null : _splitCaption(split, expense.id);
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: AppTheme.flatCard(context, radius: AppTheme.radiusMd),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: Colors.transparent,
        child: ListTile(
          onTap: onTap,
          onLongPress: () => _confirmDelete(context),
          leading: Container(
            width: 52,
            height: 52,
            padding: photos.isEmpty ? EdgeInsets.zero : const EdgeInsets.all(3),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: AppTheme.surfaceMuted(context),
              borderRadius: BorderRadius.circular(10),
            ),
            child: photos.isEmpty
                ? Icon(
                    LucideIcons.receipt,
                    color: AppTheme.textMuted(context, opacity: 0.4),
                  )
                : GestureDetector(
                    onTap: () => _openReceipt(context, photos, 0),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(7),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          buildAttachmentThumbnail(
                            context,
                            photos.first,
                            fit: BoxFit.cover,
                          ),
                          if (photos.length > 1)
                            Positioned(
                              right: 2,
                              bottom: 2,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                  vertical: 1,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.black.withValues(alpha: 0.55),
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  '${photos.length}',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
          ),
          title: Text(
            expense.title,
            style: AppTextStyles.body(
              weight: FontWeight.w600,
              color: AppTheme.textPrimary(context),
            ),
          ),
          subtitle: Text(
            '${expense.category} · ${DateFormat('d MMM').format(expense.date)}'
            '${splitLine == null ? '' : '\n$splitLine'}',
            style: AppTextStyles.caption(
              color: AppTheme.textMuted(context, opacity: 0.4),
            ),
          ),
          trailing: Text(
            '${expense.amount.toStringAsFixed(2)} ${expense.currency}',
            style: AppTextStyles.bodyBold(color: AppTheme.textPrimary(context)),
          ),
        ),
      ),
    );
  }
}

class _DocumentsTab extends ConsumerWidget {
  const _DocumentsTab({
    required this.userId,
    required this.trip,
    required this.color,
  });

  final String userId;
  final Trip trip;
  final Color color;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ids = (userId: userId, tripId: trip.id);
    final documentsAsync = ref.watch(documentsProvider(ids));

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Row(
            children: [
              Icon(
                LucideIcons.lock,
                size: 14,
                color: AppTheme.textMuted(context, opacity: 0.4),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Stored only on this device — never uploaded.',
                  style: AppTextStyles.caption(
                    color: AppTheme.textMuted(context, opacity: 0.4),
                  ),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: documentsAsync.when(
            loading: () => const ListRowShimmerList(count: 4),
            error: (error, _) => Center(child: Text('$error')),
            data: (documents) {
              if (documents.isEmpty) {
                return const EmptyState(
                  icon: LucideIcons.images,
                  title: 'No photos yet',
                  message:
                      'Tap + to start a photo entry for a day of your trip.',
                );
              }
              return GridView.builder(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  crossAxisSpacing: 12,
                  mainAxisSpacing: 12,
                  childAspectRatio: 0.8,
                ),
                itemCount: documents.length,
                itemBuilder: (context, index) {
                  final document = documents[index];
                  return _DocumentCard(
                    document: document,
                    onEdit: () => showDocumentFormSheet(
                      context,
                      userId: userId,
                      tripId: trip.id,
                      documentToEdit: document,
                    ),
                    onDelete: () => ref
                        .read(documentsRepositoryProvider)
                        .deleteDocument(userId: userId, documentId: document.id)
                        .then((_) {
                          if (!context.mounted) return;
                          ref.invalidate(documentsProvider(ids));
                          ref.invalidate(allDocumentsProvider(userId));
                          refreshDocumentReminders(
                            documents: ref.read(documentsRepositoryProvider),
                            notifications: ref.read(notificationServiceProvider),
                            userId: userId,
                          );
                        }),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }
}

class _DocumentCard extends StatelessWidget {
  const _DocumentCard({
    required this.document,
    required this.onEdit,
    required this.onDelete,
  });

  final TravelDocument document;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  void _openViewer(BuildContext context, int index) {
    final paths = document.imagePaths;
    // A single file with no in-app preview goes straight to its own app.
    if (paths.length == 1 && !isImageAttachment(paths.first) && !isPdfAttachment(paths.first)) {
      openAttachmentExternally(context, paths.first);
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => PhotoViewerPage(
          imagePaths: document.imagePaths,
          initialIndex: index,
          title: document.title,
        ),
      ),
    );
  }

  // The stored files are encrypted, so the share sheet gets temporary
  // decrypted copies. A new LocalVault is fine: the key is shared.
  Future<void> _share() {
    return LocalVault().withDecryptedCopies(
      document.imagePaths,
      (files) => SharePlus.instance.share(
        ShareParams(files: files, text: document.title),
      ),
    );
  }

  Color _expiryColor(BuildContext context) => document.expiryNeedsAttention(todayDate())
      ? AppTheme.coral
      : AppTheme.textMuted(context, opacity: 0.7);

  Future<void> _confirmDelete(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete entry?'),
        content: Text('"${document.title}" and its photos will be deleted.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(
              'Delete',
              style: TextStyle(
                color: Theme.of(dialogContext).colorScheme.error,
              ),
            ),
          ),
        ],
      ),
    );
    if (confirmed == true) onDelete();
  }

  @override
  Widget build(BuildContext context) {
    final hasPhotos = document.imagePaths.isNotEmpty;
    return Container(
      decoration: AppTheme.flatCard(context, radius: AppTheme.radiusMd),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: hasPhotos ? () => _openViewer(context, 0) : onEdit,
          onLongPress: () => _confirmDelete(context),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: hasPhotos
                    ? Stack(
                        fit: StackFit.expand,
                        children: [
                          buildAttachmentThumbnail(
                            context,
                            document.imagePaths.first,
                            fit: BoxFit.cover,
                          ),
                          if (document.imagePaths.length > 1)
                            Positioned(
                              right: 6,
                              bottom: 6,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.black.withValues(alpha: 0.55),
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(
                                      LucideIcons.images,
                                      size: 11,
                                      color: Colors.white,
                                    ),
                                    const SizedBox(width: 3),
                                    Text(
                                      '${document.imagePaths.length}',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      )
                    : Container(
                        color: AppTheme.surfaceMuted(context),
                        alignment: Alignment.center,
                        child: Icon(
                          LucideIcons.images,
                          size: 28,
                          color: AppTheme.textMuted(context, opacity: 0.3),
                        ),
                      ),
              ),
              if (document.expiryDate != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 6, 10, 0),
                  child: Row(
                    children: [
                      Icon(
                        LucideIcons.calendarClock,
                        size: 13,
                        color: _expiryColor(context),
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          'Expires ${DateFormat('d MMM yyyy').format(calendarDayOf(document.expiryDate!))}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyles.caption(color: _expiryColor(context)),
                        ),
                      ),
                    ],
                  ),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 8, 4, 4),
                child: Row(
                  children: [
                    Expanded(
                      child: GestureDetector(
                        onTap: onEdit,
                        child: Text(
                          document.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyles.bodyBold(
                            color: AppTheme.textPrimary(context),
                          ),
                        ),
                      ),
                    ),
                    IconButton(
                      icon: Icon(
                        LucideIcons.pencil,
                        size: 16,
                        color: AppTheme.textMuted(context, opacity: 0.4),
                      ),
                      tooltip: 'Edit',
                      onPressed: onEdit,
                    ),
                    IconButton(
                      icon: Icon(
                        LucideIcons.share2,
                        size: 16,
                        color: AppTheme.textMuted(context, opacity: 0.4),
                      ),
                      tooltip: 'Share',
                      onPressed: hasPhotos ? _share : null,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// "Paid by Asha · split 3 ways", or null when the expense has no split.
String? _splitCaption(TripSplit split, String expenseId) {
  final entry = split.splits[expenseId];
  if (entry == null) return null;
  final payer = split.person(entry.paidById)?.name;
  if (payer == null) return null;
  final ways = entry.shares.length;
  return 'Paid by $payer · split $ways ${ways == 1 ? 'way' : 'ways'}'
      '${entry.isEqual ? '' : ' (custom shares)'}';
}
