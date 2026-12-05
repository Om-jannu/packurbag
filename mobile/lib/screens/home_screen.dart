import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:shimmer/shimmer.dart';

import '../data/repositories/weather_repository.dart';
import '../models/itinerary_item.dart';
import '../models/trip.dart';
import '../providers/auth_provider.dart';
import '../providers/documents_providers.dart';
import '../providers/repository_providers.dart';
import '../providers/trip_providers.dart';
import '../theme/app_theme.dart';
import '../utils.dart';
import '../widgets/attachment_thumbnail.dart';
import '../widgets/category_color.dart';
import '../widgets/empty_state.dart';
import '../widgets/expense_form_sheet.dart';
import '../widgets/home_dashboard_shimmer.dart';
import '../widgets/load_error_state.dart';
import '../widgets/photo_viewer_page.dart';
import '../widgets/trip_calendar_card.dart';
import '../widgets/trip_form_sheet.dart';
import '../widgets/trips_freshness_chip.dart';
import '../widgets/weather_icon.dart';

final _weatherByCityProvider = FutureProvider.family<Weather, String>((
  ref,
  city,
) {
  return ref.watch(weatherRepositoryProvider).fetchWeatherByCity(city);
});

final _inrRatesProvider = FutureProvider<Map<String, double>>((ref) {
  return ref.watch(currencyRepositoryProvider).fetchUsdBaseRates();
});

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  DateTime _focusedDay = DateTime.now();
  DateTime? _selectedDay;

  Trip? _nextTrip(List<Trip> trips) {
    // Compare calendar days, so a trip still counts on its last day.
    final today = todayDate();
    final upcoming = trips.where((t) => !calendarDayOf(t.endDate).isBefore(today)).toList()
      ..sort((a, b) => a.startDate.compareTo(b.startDate));
    return upcoming.isEmpty ? null : upcoming.first;
  }

  List<Trip> _tripsOnDay(List<Trip> trips, DateTime day) {
    final d = DateTime(day.year, day.month, day.day);
    return trips.where((t) {
      final start = DateTime(
        t.startDate.year,
        t.startDate.month,
        t.startDate.day,
      );
      final end = DateTime(t.endDate.year, t.endDate.month, t.endDate.day);
      return !d.isBefore(start) && !d.isAfter(end);
    }).toList();
  }

  List<({Trip trip, ItineraryItem item})> _upcomingItinerary(List<Trip> trips) {
    // Compare calendar days, so today's items stay listed all day instead
    // of dropping out once the clock passes their stored midnight.
    final today = todayDate();
    final weekFromToday = today.add(const Duration(days: 7));
    final entries = <({Trip trip, ItineraryItem item})>[];
    for (final trip in trips) {
      for (final item in trip.itinerary) {
        final day = calendarDayOf(item.date);
        if (!item.completed && !day.isBefore(today) && day.isBefore(weekFromToday)) {
          entries.add((trip: trip, item: item));
        }
      }
    }
    entries.sort((a, b) => a.item.date.compareTo(b.item.date));
    return entries.take(5).toList();
  }

  @override
  Widget build(BuildContext context) {
    final userId = ref.watch(authProvider).value?.id;
    final tripsAsync = userId == null ? null : ref.watch(tripsProvider(userId));

    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(color: AppTheme.borderMuted(context)),
                ),
              ),
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: Image.asset(
                      'assets/packurbag-logo.png',
                      width: 26,
                      height: 26,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'Packurbag',
                    style: AppTextStyles.appBarTitle(
                      color: AppTheme.textPrimary(context),
                    ),
                  ),
                ],
              ),
            ),
            if (userId != null) TripsFreshnessChip(userId: userId),
            Expanded(
              child: tripsAsync == null
                  ? const SizedBox.shrink()
                  : tripsAsync.when(
                      loading: () => const HomeDashboardShimmer(),
                      error: (error, _) => LoadErrorState(
                        error: error,
                        onRetry: () => ref.invalidate(tripsProvider(userId!)),
                      ),
                      data: (trips) {
                        final nextTrip = _nextTrip(trips);
                        final upcomingItinerary = _upcomingItinerary(trips);
                        final ongoingCount = trips
                            .where(
                              (t) =>
                                  _tripsOnDay([t], DateTime.now()).isNotEmpty,
                            )
                            .length;

                        return ListView(
                          padding: const EdgeInsets.all(16),
                          children: [
                            if (nextTrip == null)
                              EmptyState(
                                icon: LucideIcons.briefcase,
                                title: 'No upcoming trips',
                                message:
                                    'Plan your next adventure to see it here.',
                                action: FilledButton.icon(
                                  onPressed: () => showTripFormSheet(
                                    context,
                                    userId: userId!,
                                  ),
                                  icon: const Icon(LucideIcons.plus),
                                  label: const Text('Plan a trip'),
                                ),
                              )
                            else ...[
                              _CountdownCard(trip: nextTrip, userId: userId!),
                              const SizedBox(height: 12),
                              _WeatherCard(destination: nextTrip.destination),
                              const SizedBox(height: 12),
                              _CurrencySnippetCard(
                                targetCurrency: nextTrip.budgetCurrency,
                              ),
                            ],
                            const SizedBox(height: 20),
                            _QuickStatsRow(
                              tripCount: trips.length,
                              ongoingCount: ongoingCount,
                              nextTrip: nextTrip,
                            ),
                            const SizedBox(height: 20),
                            Text(
                              'Trip calendar',
                              style: AppTextStyles.sectionTitle(
                                color: AppTheme.textPrimary(context),
                              ),
                            ),
                            const SizedBox(height: 8),
                            TripCalendarCard(
                              focusedMonth: _focusedDay,
                              selectedDay: _selectedDay,
                              tripsOnDay: (day) => _tripsOnDay(trips, day),
                              onDaySelected: (day) => setState(() {
                                _selectedDay = day;
                                _focusedDay = day;
                              }),
                              onMonthChanged: (month) =>
                                  setState(() => _focusedDay = month),
                            ),
                            if (upcomingItinerary.isNotEmpty) ...[
                              const SizedBox(height: 20),
                              Text(
                                'Coming up this week',
                                style: AppTextStyles.sectionTitle(
                                  color: AppTheme.textPrimary(context),
                                ),
                              ),
                              const SizedBox(height: 8),
                              Container(
                                decoration: AppTheme.flatCard(context),
                                clipBehavior: Clip.antiAlias,
                                padding: const EdgeInsets.symmetric(
                                  vertical: 4,
                                ),
                                child: Material(
                                  color: Colors.transparent,
                                  child: Column(
                                    children: [
                                      for (final entry in upcomingItinerary)
                                        ListTile(
                                          leading: Icon(
                                            LucideIcons.calendarClock,
                                            color: parseCategoryColor(
                                              entry.trip.coverColor,
                                            ),
                                          ),
                                          title: Text(
                                            entry.item.text,
                                            style: AppTextStyles.label(
                                              color: AppTheme.textPrimary(
                                                context,
                                              ),
                                            ),
                                          ),
                                          subtitle: Text(
                                            '${entry.trip.title} · ${DateFormat('E, d MMM').format(entry.item.date)}',
                                            style: AppTextStyles.micro(
                                              color: AppTheme.textMuted(
                                                context,
                                                opacity: 0.4,
                                              ),
                                            ),
                                          ),
                                          onTap: () => context.push(
                                            '/trips/detail',
                                            extra: entry.trip,
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                            const SizedBox(height: 20),
                            Text(
                              'Recent photos',
                              style: AppTextStyles.sectionTitle(
                                color: AppTheme.textPrimary(context),
                              ),
                            ),
                            const SizedBox(height: 8),
                            _RecentPhotosStrip(userId: userId!),
                          ],
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CountdownCard extends StatelessWidget {
  const _CountdownCard({required this.trip, required this.userId});
  final Trip trip;
  final String userId;

  @override
  Widget build(BuildContext context) {
    final color = parseCategoryColor(trip.coverColor);
    final today = todayDate();
    final start = calendarDayOf(trip.startDate);
    final end = calendarDayOf(trip.endDate);
    final isOngoing = !today.isBefore(start) && !today.isAfter(end);
    final daysUntil = start.difference(today).inDays;

    return Material(
      color: color.withValues(alpha: 0.15),
      borderRadius: BorderRadius.circular(AppTheme.radiusLg),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppTheme.radiusLg),
        onTap: () => context.push('/trips/detail', extra: trip),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      (isOngoing
                              ? "You're in ${trip.destination}!"
                              : 'Next up')
                          .toUpperCase(),
                      style: AppTextStyles.tag(color: color),
                    ),
                  ),
                  Material(
                    color: color.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(999),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(999),
                      onTap: () => showExpenseFormSheet(
                        context,
                        userId: userId,
                        tripId: trip.id,
                        defaultCurrency: trip.budgetCurrency,
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(LucideIcons.receipt, size: 13, color: color),
                            const SizedBox(width: 4),
                            Text('Add budget', style: AppTextStyles.tag(color: color)),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                trip.title,
                style: AppTextStyles.appBarTitle(
                  color: AppTheme.textPrimary(context),
                ),
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  Icon(LucideIcons.mapPin, size: 15, color: color),
                  const SizedBox(width: 4),
                  Text(
                    trip.destination,
                    style: AppTextStyles.label(
                      color: AppTheme.textMuted(context, opacity: 0.7),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                isOngoing
                    ? 'Enjoy your trip!'
                    : 'In $daysUntil day${daysUntil == 1 ? '' : 's'}',
                style: AppTextStyles.bodyBold(color: color),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _WeatherCard extends ConsumerWidget {
  const _WeatherCard({required this.destination});
  final String destination;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final weatherAsync = ref.watch(_weatherByCityProvider(destination));

    return Container(
      decoration: AppTheme.flatCard(context),
      padding: const EdgeInsets.all(14),
      child: weatherAsync.when(
        loading: () {
          final colorScheme = Theme.of(context).colorScheme;
          return Shimmer.fromColors(
            baseColor: colorScheme.surfaceContainerHigh,
            highlightColor: colorScheme.surfaceContainerHighest,
            child: Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 120,
                        height: 12,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(6),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Container(
                        width: 80,
                        height: 10,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(6),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
        error: (error, _) => Row(
          children: [
            Icon(LucideIcons.cloudOff, color: AppTheme.textMuted(context)),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'Weather unavailable for $destination',
                style: AppTextStyles.label(color: AppTheme.textMuted(context)),
              ),
            ),
            IconButton(
              tooltip: 'Try again',
              icon: const Icon(LucideIcons.refreshCw, size: 18),
              onPressed: () => ref.invalidate(_weatherByCityProvider(destination)),
            ),
          ],
        ),
        data: (weather) => Row(
          children: [
            // A bundled icon instead of OpenWeatherMap's image, so the phone
            // never contacts OpenWeatherMap, as the privacy page promises.
            Icon(weatherIcon(weather.icon), size: 30, color: AppTheme.amber),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${weather.tempCelsius.round()}°C in ${weather.cityName}',
                    style: AppTextStyles.label(
                      color: AppTheme.textPrimary(context),
                    ),
                  ),
                  Text(
                    weather.description,
                    style: AppTextStyles.micro(
                      color: AppTheme.textMuted(context, opacity: 0.4),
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

class _CurrencySnippetCard extends ConsumerWidget {
  const _CurrencySnippetCard({required this.targetCurrency});
  final String targetCurrency;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (targetCurrency == 'INR') return const SizedBox.shrink();
    final ratesAsync = ref.watch(_inrRatesProvider);

    return Container(
      decoration: AppTheme.flatCard(context),
      padding: const EdgeInsets.all(14),
      child: ratesAsync.when(
        loading: () {
          final colorScheme = Theme.of(context).colorScheme;
          return Shimmer.fromColors(
            baseColor: colorScheme.surfaceContainerHigh,
            highlightColor: colorScheme.surfaceContainerHighest,
            child: Container(
              width: 160,
              height: 14,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(6),
              ),
            ),
          );
        },
        error: (error, _) => Text(
          'Currency rates unavailable',
          style: AppTextStyles.label(color: AppTheme.textMuted(context)),
        ),
        data: (rates) {
          final converted = ref
              .read(currencyRepositoryProvider)
              .convert(
                amount: 1,
                from: 'INR',
                to: targetCurrency,
                usdBaseRates: rates,
              );
          // No rate for one of the two currencies: show nothing rather than a wrong figure.
          if (converted == null) return const SizedBox.shrink();
          return Row(
            children: [
              Text('💱', style: AppTextStyles.appBarTitle()),
              const SizedBox(width: 10),
              Text(
                '1 INR ≈ ${converted.toStringAsFixed(4)} $targetCurrency',
                style: AppTextStyles.label(
                  color: AppTheme.textPrimary(context),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _QuickStatsRow extends StatelessWidget {
  const _QuickStatsRow({
    required this.tripCount,
    required this.ongoingCount,
    required this.nextTrip,
  });

  final int tripCount;
  final int ongoingCount;
  final Trip? nextTrip;

  @override
  Widget build(BuildContext context) {
    final packed = nextTrip?.packingItems.where((i) => i.packed).length ?? 0;
    final totalPacking = nextTrip?.packingItems.length ?? 0;

    return Row(
      children: [
        Expanded(
          child: _StatTile(
            icon: LucideIcons.briefcase,
            label: 'Trips',
            value: '$tripCount',
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _StatTile(
            icon: LucideIcons.plane,
            label: 'Ongoing',
            value: '$ongoingCount',
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _StatTile(
            icon: LucideIcons.luggage,
            label: 'Packed',
            value: totalPacking == 0 ? '—' : '$packed/$totalPacking',
          ),
        ),
      ],
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: AppTheme.flatCard(context),
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
      child: Column(
        children: [
          Icon(icon, size: 20, color: AppTheme.accent(context)),
          const SizedBox(height: 6),
          Text(
            value,
            style: AppTextStyles.appBarTitle(
              color: AppTheme.textPrimary(context),
            ),
          ),
          Text(
            label,
            style: AppTextStyles.micro(
              color: AppTheme.textMuted(context, opacity: 0.4),
            ),
          ),
        ],
      ),
    );
  }
}

/// A single photo drawn from a [TravelDocument], flattened across every
/// trip so the strip can show the most recent shots regardless of which
/// trip or entry they belong to — but tapping still opens a swipeable
/// viewer scoped to that photo's own document (not the whole flattened list).
class _RecentPhoto {
  const _RecentPhoto({
    required this.path,
    required this.docTitle,
    required this.docPaths,
    required this.indexInDoc,
  });

  final String path;
  final String docTitle;
  final List<String> docPaths;
  final int indexInDoc;
}

class _RecentPhotosStrip extends ConsumerWidget {
  const _RecentPhotosStrip({required this.userId});
  final String userId;

  static const _maxPhotos = 12;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final documentsAsync = ref.watch(allDocumentsProvider(userId));

    return documentsAsync.when(
      loading: () => const SizedBox(height: 72),
      error: (error, _) => const SizedBox.shrink(),
      data: (documents) {
        final photos = <_RecentPhoto>[];
        for (final doc in documents.reversed) {
          for (var i = 0; i < doc.imagePaths.length; i++) {
            photos.add(_RecentPhoto(
              path: doc.imagePaths[i],
              docTitle: doc.title,
              docPaths: doc.imagePaths,
              indexInDoc: i,
            ));
          }
          if (photos.length >= _maxPhotos) break;
        }

        if (photos.isEmpty) {
          return Container(
            decoration: AppTheme.flatCard(context),
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Icon(LucideIcons.images, color: AppTheme.textMuted(context, opacity: 0.4)),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Start a photo journal from a trip\'s Documents tab.',
                    style: AppTextStyles.label(color: AppTheme.textMuted(context, opacity: 0.5)),
                  ),
                ),
              ],
            ),
          );
        }

        return SizedBox(
          height: 72,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: photos.length.clamp(0, _maxPhotos),
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (context, index) {
              final photo = photos[index];
              return GestureDetector(
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => PhotoViewerPage(
                      imagePaths: photo.docPaths,
                      initialIndex: photo.indexInDoc,
                      title: photo.docTitle,
                    ),
                  ),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: SizedBox(
                    width: 72,
                    height: 72,
                    child: buildAttachmentThumbnail(context, photo.path, fit: BoxFit.cover),
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }
}
