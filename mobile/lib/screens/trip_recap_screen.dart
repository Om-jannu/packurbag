import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../data/repositories/currency_repository.dart';
import '../data/split_models.dart';
import '../models/trip.dart';
import '../providers/auth_provider.dart';
import '../providers/repository_providers.dart';
import '../providers/split_providers.dart';
import '../providers/trip_providers.dart';
import '../theme/app_theme.dart';
import '../utils/expense_story.dart';
import '../utils/split_settlement.dart';
import '../utils/trip_recap.dart';
import '../widgets/story_share_sheet.dart';
import '../widgets/sub_screen_header.dart';

/// A summary of one trip, worked out on the phone from the trip data it
/// already has. The saved exchange rates (if any) are read from the phone;
/// nothing is fetched.
class TripRecapScreen extends ConsumerStatefulWidget {
  const TripRecapScreen({super.key, required this.trip});

  final Trip trip;

  @override
  ConsumerState<TripRecapScreen> createState() => _TripRecapScreenState();
}

class _TripRecapScreenState extends ConsumerState<TripRecapScreen> {
  late final Future<StoredRates?> _stored;

  @override
  void initState() {
    super.initState();
    _stored = ref.read(currencyRepositoryProvider).loadStoredRates();
  }

  @override
  Widget build(BuildContext context) {
    final userId = ref.watch(authProvider).value?.id;
    final live = userId == null ? null : ref.watch(tripsProvider(userId)).value;
    final trip = live?.where((t) => t.id == widget.trip.id).firstOrNull ?? widget.trip;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            const SubScreenHeader(title: 'Trip recap'),
            Expanded(
              child: FutureBuilder<StoredRates?>(
                future: _stored,
                builder: (context, snapshot) {
                  if (snapshot.connectionState != ConnectionState.done) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  final recap = computeRecap(trip, usdRates: snapshot.data?.rates);
                  final split = userId == null
                      ? null
                      : ref.watch(tripSplitProvider((userId: userId, tripId: trip.id))).value;
                  final rates = snapshot.data?.rates;
                  final summary = split == null || split.splits.isEmpty
                      ? null
                      : computeSettlement(trip: trip, split: split, usdRates: rates ?? const {});
                  final story = computeStory(
                    trip,
                    split: split,
                    summary: summary,
                    usdRates: rates,
                    youName: ref.watch(authProvider).value?.username ?? youPersonName,
                  );
                  return _RecapBody(trip: trip, recap: recap, ratesAt: snapshot.data?.timestamp, story: story);
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RecapBody extends StatelessWidget {
  const _RecapBody({required this.trip, required this.recap, required this.ratesAt, required this.story});

  final Trip trip;
  final TripRecap recap;
  final DateTime? ratesAt;
  final ExpenseStory story;

  String _money(double value) =>
      '${NumberFormat('#,##0.##').format(value)} ${recap.budgetCurrency}';

  @override
  Widget build(BuildContext context) {
    final dates = DateFormat('d MMM yyyy');
    final maxSpend = recap.categories.fold<double>(0, (m, c) => (c.converted ?? 0) > m ? c.converted! : m);
    final budget = recap.budgetAmount;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          decoration: AppTheme.flatCard(context),
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(trip.title, style: AppTextStyles.appBarTitle(color: AppTheme.textPrimary(context))),
              const SizedBox(height: 4),
              Text(
                recap.destination,
                key: const Key('recapDestination'),
                style: AppTextStyles.body(color: AppTheme.textMuted(context)),
              ),
              const SizedBox(height: 2),
              Text(
                '${dates.format(trip.startDate.toUtc())} to ${dates.format(trip.endDate.toUtc())}',
                style: AppTextStyles.caption(color: AppTheme.textMuted(context)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(child: _Stat(label: 'Days', value: '${recap.dayCount}')),
            const SizedBox(width: 8),
            Expanded(child: _Stat(label: 'Itinerary items', value: '${recap.itineraryItems}')),
            const SizedBox(width: 8),
            Expanded(child: _Stat(label: 'Done', value: '${recap.completedItems}')),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          recap.itineraryItems == 0
              ? 'Nothing planned in the itinerary.'
              : '${recap.daysWithItems} of ${recap.dayCount} days have something planned.',
          key: const Key('recapDays'),
          style: AppTextStyles.caption(color: AppTheme.textMuted(context)),
        ),
        const SizedBox(height: 20),
        Text('SPENDING', style: AppTextStyles.tag(color: AppTheme.textMuted(context, opacity: 0.4))),
        const SizedBox(height: 8),
        if (recap.expenseCount == 0)
          Text(
            'No expenses recorded.',
            key: const Key('recapNoExpenses'),
            style: AppTextStyles.body(color: AppTheme.textMuted(context)),
          )
        else ...[
          Text(
            budget == null
                ? 'Spent ${_money(recap.totalSpent)}'
                : 'Spent ${_money(recap.totalSpent)} of ${_money(budget)}',
            key: const Key('recapTotal'),
            style: AppTextStyles.bodyBold(color: AppTheme.textPrimary(context)),
          ),
          if (recap.unconverted.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              'Rates unavailable, not included in the total: ${(recap.unconverted.toList()..sort()).join(', ')}. Shown separately below.',
              key: const Key('recapUnconverted'),
              style: AppTextStyles.caption(color: AppTheme.textMuted(context)),
            ),
          ],
          if (ratesAt != null) ...[
            const SizedBox(height: 4),
            Text(
              'Converted with rates saved on ${DateFormat('d MMM yyyy').format(ratesAt!.toLocal())}.',
              style: AppTextStyles.caption(color: AppTheme.textMuted(context)),
            ),
          ],
          const SizedBox(height: 12),
          for (final category in recap.categories)
            _CategoryBar(
              category: category,
              fraction: maxSpend <= 0 ? 0 : (category.converted ?? 0) / maxSpend,
              currency: recap.budgetCurrency,
            ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            key: const Key('shareStory'),
            onPressed: () => showStoryShareSheet(context, story),
            icon: const Icon(LucideIcons.share2, size: 16),
            label: const Text('Share spending story'),
          ),
        ],
      ],
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: AppTheme.flatCard(context),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      child: Column(
        children: [
          Text(value, style: AppTextStyles.appBarTitle(color: AppTheme.textPrimary(context))),
          const SizedBox(height: 2),
          Text(
            label,
            textAlign: TextAlign.center,
            style: AppTextStyles.caption(color: AppTheme.textMuted(context)),
          ),
        ],
      ),
    );
  }
}

class _CategoryBar extends StatelessWidget {
  const _CategoryBar({required this.category, required this.fraction, required this.currency});

  final CategorySpend category;
  final double fraction;
  final String currency;

  @override
  Widget build(BuildContext context) {
    final color = AppTheme.accent(context);
    final fmt = NumberFormat('#,##0.##');
    final convertedAny = category.byCurrency.keys.any((c) => !category.unconverted.contains(c));
    // Every figure names its currency. The bar and the figure at the right are
    // in the budget currency; the amounts as entered are listed underneath
    // whenever they differ from it, with the currencies that could not be
    // converted named as such.
    final headline = convertedAny ? '${fmt.format(category.converted ?? 0)} $currency' : 'No rate';
    final entered = [
      for (final entry in (category.byCurrency.entries.toList()..sort((a, b) => a.key.compareTo(b.key))))
        '${fmt.format(entry.value)} ${entry.key}'
            '${category.unconverted.contains(entry.key) ? ' (not converted, no saved rate)' : ''}',
    ];
    final onlyBudgetCurrency = category.byCurrency.length == 1 && category.byCurrency.containsKey(currency);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  category.category,
                  style: AppTextStyles.label(color: AppTheme.textPrimary(context), weight: FontWeight.w700),
                ),
              ),
              Text(headline, style: AppTextStyles.caption(color: AppTheme.textMuted(context))),
            ],
          ),
          if (!onlyBudgetCurrency)
            Text(
              entered.join(' + '),
              style: AppTextStyles.caption(color: AppTheme.textMuted(context, opacity: 0.6)),
            ),
          const SizedBox(height: 4),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: fraction.clamp(0.0, 1.0),
              minHeight: 8,
              color: color,
              backgroundColor: AppTheme.borderMuted(context),
            ),
          ),
        ],
      ),
    );
  }
}
