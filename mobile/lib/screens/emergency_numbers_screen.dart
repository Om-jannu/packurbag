import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/emergency_numbers.dart';
import '../theme/app_theme.dart';
import '../widgets/sub_screen_header.dart';

/// Emergency numbers from public listings, built into the app so they read
/// offline. Tapping a number opens the phone's dialer with it filled in; the
/// user presses call. Nothing is dialed by the app.
class EmergencyNumbersScreen extends StatelessWidget {
  const EmergencyNumbersScreen({super.key, this.openDialer = _openDialer});

  /// How a tapped number reaches the dialer (replaceable in tests).
  final Future<void> Function(String number) openDialer;

  static Future<void> _openDialer(String number) async {
    await launchUrl(Uri(scheme: 'tel', path: number));
  }

  @override
  Widget build(BuildContext context) {
    final muted = AppTextStyles.caption(color: AppTheme.textMuted(context));
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            const SubScreenHeader(title: 'Emergency numbers'),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Text(
                    'Emergency numbers, from public listings. Numbers change. Verify locally before you rely on them.',
                    key: const Key('numbersHeader'),
                    style: AppTextStyles.bodyBold(color: AppTheme.textPrimary(context)),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Source and date checked: $emergencyNumbersSource, $emergencyNumbersChecked.',
                    key: const Key('numbersSource'),
                    style: muted,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Packurbag SOS does not contact emergency services. It calls and texts your saved contacts.',
                    key: const Key('numbersSosNote'),
                    style: AppTextStyles.caption(color: AppTheme.coral),
                  ),
                  const SizedBox(height: 16),
                  for (final entry in emergencyNumbers) ...[
                    _EntryCard(entry: entry, openDialer: openDialer),
                    const SizedBox(height: 8),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EntryCard extends StatelessWidget {
  const _EntryCard({required this.entry, required this.openDialer});

  final EmergencyNumberEntry entry;
  final Future<void> Function(String number) openDialer;

  @override
  Widget build(BuildContext context) {
    final rows = <(String, String)>[
      if (entry.general != null) ('Emergency', entry.general!),
      if (entry.police != null) ('Police', entry.police!),
      if (entry.ambulance != null) ('Ambulance', entry.ambulance!),
      if (entry.fire != null) ('Fire', entry.fire!),
    ];
    return Container(
      decoration: AppTheme.flatCard(context),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(entry.country, style: AppTextStyles.bodyBold(color: AppTheme.textPrimary(context))),
          const SizedBox(height: 6),
          for (final (label, number) in rows)
            InkWell(
              key: Key('number_${entry.regions.first}_$label'),
              onTap: () => openDialer(number),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(label, style: AppTextStyles.body(color: AppTheme.textMuted(context))),
                    ),
                    Text(number, style: AppTextStyles.bodyBold(color: AppTheme.accent(context))),
                    const SizedBox(width: 8),
                    Icon(LucideIcons.phone, size: 16, color: AppTheme.accent(context)),
                  ],
                ),
              ),
            ),
          if (entry.note.isNotEmpty)
            Text(entry.note, style: AppTextStyles.caption(color: AppTheme.textMuted(context))),
        ],
      ),
    );
  }
}
