import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../data/app_exception.dart';
import '../data/packing_suggestions.dart';
import '../data/repositories/weather_repository.dart';
import '../models/trip.dart';
import '../providers/repository_providers.dart';
import '../providers/trip_providers.dart';
import '../theme/app_theme.dart';
import '../utils.dart';

/// The destination's forecast and current weather, each null when its
/// request failed. Fails only when both did.
final destinationWeatherProvider =
    FutureProvider.family<({Forecast? forecast, Weather? current}), String>((
      ref,
      city,
    ) async {
      final repo = ref.watch(weatherRepositoryProvider);
      Future<T?> orNull<T>(Future<T> future) async {
        try {
          return await future;
        } on Object {
          return null;
        }
      }

      final results = await Future.wait([
        orNull(repo.fetchForecastByCity(city)),
        orNull(repo.fetchWeatherByCity(city)),
      ]);
      final forecast = results[0] as Forecast?;
      final current = results[1] as Weather?;
      if (forecast == null && current == null) {
        throw const AppException('Weather unavailable');
      }
      return (forecast: forecast, current: current);
    });

/// "Suggestions for your trip" on the packing tab: items picked by weather
/// rules. The user adds them one at a time or all at once; nothing is added
/// on its own. Hidden while loading, when offline, and when there is nothing
/// to suggest.
class PackingSuggestionsCard extends ConsumerStatefulWidget {
  const PackingSuggestionsCard({
    super.key,
    required this.userId,
    required this.trip,
    this.today,
  });

  final String userId;
  final Trip trip;

  /// Fixed in tests.
  final DateTime? today;

  @override
  ConsumerState<PackingSuggestionsCard> createState() =>
      _PackingSuggestionsCardState();
}

class _PackingSuggestionsCardState
    extends ConsumerState<PackingSuggestionsCard> {
  bool _expanded = false;
  final Set<String> _adding = {};

  Future<void> _add(List<PackingSuggestion> items) async {
    final texts = {for (final i in items) i.text};
    if (texts.any(_adding.contains)) return;
    setState(() => _adding.addAll(texts));
    try {
      await ref
          .read(packingRepositoryProvider)
          .addItems(
            userId: widget.userId,
            tripId: widget.trip.id,
            items: [for (final i in items) (i.text, i.category)],
          );
      if (!mounted) return;
      unawaited(ref.read(tripsProvider(widget.userId).notifier).refresh(afterWrite: true));
    } on AppException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(saveErrorMessage(error))));
      }
    } finally {
      if (mounted) setState(() => _adding.removeAll(texts));
    }
  }

  @override
  Widget build(BuildContext context) {
    final destination = widget.trip.destination.trim();
    if (destination.isEmpty) return const SizedBox.shrink();
    final weather = ref.watch(destinationWeatherProvider(destination)).value;
    if (weather == null) return const SizedBox.shrink();
    final suggestions = suggestPacking(
      tripStart: calendarDayOf(widget.trip.startDate),
      tripEnd: calendarDayOf(widget.trip.endDate),
      forecast: weather.forecast?.days ?? const [],
      current: weather.current,
      today: todayDate(widget.today),
      existingTexts: {for (final i in widget.trip.packingItems) i.text},
    );
    final items = suggestions.items;
    if (items.isEmpty) return const SizedBox.shrink();
    final city =
        weather.forecast?.cityName ?? weather.current?.cityName ?? destination;
    final note = suggestions.basedOnCurrentWeather
        ? (suggestions.usedForecast
              ? 'Based on the forecast, and on current weather in $city for later days'
              : 'Based on current weather in $city')
        : 'Based on the forecast for $city';
    final muted = AppTextStyles.caption(
      color: AppTheme.textMuted(context, opacity: 0.6),
    );
    final busy = _adding.isNotEmpty;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: AppTheme.flatCard(context, radius: AppTheme.radiusMd),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(AppTheme.radiusMd),
            onTap: () => setState(() => _expanded = !_expanded),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
              child: Row(
                children: [
                  Icon(
                    LucideIcons.sparkles,
                    size: 18,
                    color: AppTheme.accent(context),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Suggestions for your trip (${items.length})',
                          style: AppTextStyles.bodyBold(
                            color: AppTheme.textPrimary(context),
                          ),
                        ),
                        Text(note, style: muted),
                      ],
                    ),
                  ),
                  Icon(
                    _expanded ? LucideIcons.chevronUp : LucideIcons.chevronDown,
                    size: 18,
                    color: AppTheme.textMuted(context, opacity: 0.6),
                  ),
                ],
              ),
            ),
          ),
          if (_expanded) ...[
            // Capped and scrollable, so the packing list below keeps its room.
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 200),
              child: SingleChildScrollView(
                child: Column(
                  children: [
                    for (final item in items)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(12, 0, 4, 0),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    item.text,
                                    style: AppTextStyles.body(
                                      color: AppTheme.textPrimary(context),
                                    ),
                                  ),
                                  Text(item.reason, style: muted),
                                ],
                              ),
                            ),
                            TextButton.icon(
                              onPressed: busy ? null : () => _add([item]),
                              icon: const Icon(LucideIcons.plus, size: 16),
                              label: Text(
                                'Add',
                                semanticsLabel: 'Add ${item.text}',
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 4, 8),
              child: Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: busy ? null : () => _add(items),
                  child: Text('Add all ${items.length}'),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
