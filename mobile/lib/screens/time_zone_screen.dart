import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:timezone/timezone.dart' as tz;

import '../data/destination_timezones.dart';
import '../models/trip.dart';
import '../providers/auth_provider.dart';
import '../providers/repository_providers.dart';
import '../providers/time_zone_providers.dart';
import '../theme/app_theme.dart';
import '../utils/jet_lag.dart';
import '../utils/local_time_zone.dart';
import '../utils/time_zones.dart';
import '../widgets/sub_screen_header.dart';

/// Home and destination clocks, the difference between them on the trip's
/// start date, and general jet-lag tips. The zone data ships with the app, so
/// nothing is fetched.
class TimeZoneScreen extends ConsumerStatefulWidget {
  const TimeZoneScreen({super.key, required this.trip});

  final Trip trip;

  @override
  ConsumerState<TimeZoneScreen> createState() => _TimeZoneScreenState();
}

class _TimeZoneScreenState extends ConsumerState<TimeZoneScreen> {
  Timer? _ticker;
  bool _loaded = false;
  String? _homeName;
  LocalTimeZoneSource? _homeSource;
  String? _destinationName;
  bool _destinationGuessed = false;
  late DateTime _now;

  @override
  void initState() {
    super.initState();
    ensureTimeZonesInitialised();
    _now = ref.read(clockProvider)();
    _ticker = Timer.periodic(const Duration(seconds: 20), (_) {
      if (mounted) setState(() => _now = ref.read(clockProvider)());
    });
    _load();
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    final userId = (await ref.read(authProvider.future))?.id;
    final homeZone = await ref.read(localTimeZoneProvider)();
    String? saved;
    if (userId != null) {
      saved = await ref.read(tripZoneRepositoryProvider).load(userId: userId, tripId: widget.trip.id);
    }
    final guessed = saved == null ? lookupZone(widget.trip.destination) : null;
    if (!mounted) return;
    setState(() {
      _homeName = homeZone.name;
      _homeSource = homeZone.source;
      _destinationName = saved ?? guessed;
      _destinationGuessed = saved == null && guessed != null;
      _loaded = true;
    });
  }

  Future<void> _pick() async {
    final chosen = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      builder: (context) => const _ZonePicker(),
    );
    if (chosen == null) return;
    final userId = ref.read(authProvider).value?.id;
    if (userId != null) {
      await ref.read(tripZoneRepositoryProvider).save(userId: userId, tripId: widget.trip.id, zone: chosen);
    }
    if (!mounted) return;
    setState(() {
      _destinationName = chosen;
      _destinationGuessed = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final muted = AppTextStyles.caption(color: AppTheme.textMuted(context));
    final homeSource = _homeSource;
    final homeUnknown = _loaded && homeSource == LocalTimeZoneSource.utc;
    final homeGuessed = _loaded && homeSource == LocalTimeZoneSource.offsetGuess;
    final home = locationOrNull(_homeName ?? 'UTC') ?? tz.UTC;
    final destinationName = _destinationName;
    final destination = destinationName == null ? null : locationOrNull(destinationName);
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            const SubScreenHeader(title: 'Time zone & jet lag'),
            Expanded(
              child: !_loaded
                  ? const Center(child: CircularProgressIndicator())
                  : ListView(
                      padding: const EdgeInsets.all(16),
                      children: [
                        if (homeGuessed) ...[
                          Text(
                            "This phone's time zone name could not be read. $_homeName was picked "
                            'because it has the same time offset as your phone. The clock is right; '
                            'the city may differ.',
                            key: const Key('homeGuessed'),
                            style: muted,
                          ),
                          const SizedBox(height: 8),
                        ],
                        if (homeUnknown) ...[
                          Text(
                            "This phone's time zone could not be read, so UTC is used as home.",
                            key: const Key('homeFallback'),
                            style: muted,
                          ),
                          const SizedBox(height: 8),
                        ],
                        _ClockCard(
                          keyName: 'homeClock',
                          label: 'Home',
                          zoneName: _homeName ?? 'UTC',
                          time: tz.TZDateTime.from(_now, home),
                        ),
                        const SizedBox(height: 8),
                        if (destination == null)
                          _NoDestination(destination: widget.trip.destination, onPick: _pick)
                        else ...[
                          _ClockCard(
                            keyName: 'destinationClock',
                            label: 'Destination',
                            zoneName: destinationName!,
                            time: tz.TZDateTime.from(_now, destination),
                          ),
                          if (_destinationGuessed) ...[
                            const SizedBox(height: 6),
                            Text(
                              'Guessed from "${widget.trip.destination}". Change it if it is wrong.',
                              key: const Key('zoneGuessed'),
                              style: muted,
                            ),
                          ],
                          const SizedBox(height: 12),
                          ..._comparison(context, home, destination),
                        ],
                        const SizedBox(height: 12),
                        OutlinedButton.icon(
                          key: const Key('changeZone'),
                          onPressed: _pick,
                          icon: const Icon(LucideIcons.globe, size: 16),
                          label: const Text('Change time zone'),
                        ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _comparison(BuildContext context, tz.Location home, tz.Location destination) {
    final result = compareZones(home: home, destination: destination, tripStart: widget.trip.startDate);
    return [
      Text(
        describeDifference(result.difference),
        key: const Key('zoneDifference'),
        style: AppTextStyles.bodyBold(color: AppTheme.textPrimary(context)),
      ),
      const SizedBox(height: 2),
      Text(
        'Worked out for the trip start date, so daylight saving is included.',
        style: AppTextStyles.caption(color: AppTheme.textMuted(context)),
      ),
      const SizedBox(height: 12),
      Container(
        key: const Key('jetLagCard'),
        decoration: AppTheme.flatCard(context),
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Jet lag', style: AppTextStyles.bodyBold(color: AppTheme.textPrimary(context))),
            const SizedBox(height: 6),
            for (final tip in result.tips)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Text(tip, style: AppTextStyles.body(color: AppTheme.textPrimary(context))),
              ),
          ],
        ),
      ),
    ];
  }
}

String _titleCase(String text) => text
    .split(' ')
    .map((w) => w.isEmpty ? w : '${w[0].toUpperCase()}${w.substring(1)}')
    .join(' ');

String _clockText(tz.TZDateTime time) =>
    '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';

class _ClockCard extends StatelessWidget {
  const _ClockCard({
    required this.keyName,
    required this.label,
    required this.zoneName,
    required this.time,
  });

  final String keyName;
  final String label;
  final String zoneName;
  final tz.TZDateTime time;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: Key(keyName),
      decoration: AppTheme.flatCard(context),
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: AppTextStyles.caption(color: AppTheme.textMuted(context))),
                const SizedBox(height: 2),
                Text(
                  zoneName.replaceAll('_', ' '),
                  style: AppTextStyles.body(color: AppTheme.textPrimary(context)),
                ),
              ],
            ),
          ),
          Text(
            _clockText(time),
            key: Key('${keyName}Time'),
            style: AppTextStyles.bodyBold(color: AppTheme.textPrimary(context)).copyWith(fontSize: 26),
          ),
        ],
      ),
    );
  }
}

class _NoDestination extends StatelessWidget {
  const _NoDestination({required this.destination, required this.onPick});

  final String destination;
  final VoidCallback onPick;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const Key('pickZonePrompt'),
      decoration: AppTheme.flatCard(context),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Pick the destination time zone',
            style: AppTextStyles.bodyBold(color: AppTheme.textPrimary(context)),
          ),
          const SizedBox(height: 4),
          Text(
            'The app has no time zone for "$destination" yet. Large countries have several zones, so choose the one you will be in.',
            style: AppTextStyles.caption(color: AppTheme.textMuted(context)),
          ),
          const SizedBox(height: 8),
          FilledButton(onPressed: onPick, child: const Text('Choose time zone')),
        ],
      ),
    );
  }
}

class _ZonePicker extends StatefulWidget {
  const _ZonePicker();

  @override
  State<_ZonePicker> createState() => _ZonePickerState();
}

class _ZonePickerState extends State<_ZonePicker> {
  final _names = allTimeZoneNames();
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final query = _query.trim().toLowerCase().replaceAll(' ', '_');
    final shown = query.isEmpty ? _names : _names.where((n) => n.toLowerCase().contains(query)).toList();
    // Places that share another zone's name in the database, such as
    // Amsterdam (Europe/Brussels), are found by their own name too.
    final places = query.isEmpty
        ? const <MapEntry<String, String>>[]
        : [
            for (final entry in destinationZones.entries)
              if (entry.key.replaceAll(' ', '_').contains(query) && !shown.contains(entry.value)) entry,
          ];
    return SizedBox(
      height: MediaQuery.of(context).size.height * 0.75,
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.of(context).viewInsets.bottom),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Choose a time zone', style: AppTextStyles.bodyBold(color: AppTheme.textPrimary(context))),
            const SizedBox(height: 8),
            TextField(
              key: const Key('zoneSearch'),
              autofocus: true,
              onChanged: (value) => setState(() => _query = value),
              decoration: InputDecoration(
                hintText: 'Search, for example Tokyo or London',
                prefixIcon: Icon(LucideIcons.search, color: AppTheme.textMuted(context)),
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: shown.isEmpty && places.isEmpty
                  ? Center(
                      child: Text(
                        'No time zone found.',
                        style: AppTextStyles.caption(color: AppTheme.textMuted(context)),
                      ),
                    )
                  : ListView.builder(
                      itemCount: shown.length + places.length,
                      itemBuilder: (context, index) {
                        if (index >= shown.length) {
                          final place = places[index - shown.length];
                          return ListTile(
                            key: Key('place_${place.key}'),
                            dense: true,
                            title: Text(_titleCase(place.key)),
                            subtitle: Text(place.value.replaceAll('_', ' ')),
                            onTap: () => Navigator.pop(context, place.value),
                          );
                        }
                        final name = shown[index];
                        return ListTile(
                          key: Key('zone_$name'),
                          dense: true,
                          title: Text(name.replaceAll('_', ' ')),
                          onTap: () => Navigator.pop(context, name),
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
