import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../data/update_checker.dart';
import '../providers/forced_update_provider.dart';
import '../providers/update_providers.dart';
import '../router.dart';
import '../services/launch_route_service.dart';
import '../services/share_intake_service.dart';
import '../services/widget_action_service.dart';
import '../theme/app_theme.dart';
import '../utils/sos_navigation.dart';
import '../widgets/update_banner.dart';
import '../widgets/update_install_button.dart';

/// Shown instead of the app when this version is below the server's minimum.
/// The safety tools below stay reachable: SOS, emergency card, lost-phone
/// card and emergency numbers. The screen is only a nudge to update; nothing
/// here touches the SOS flow.
class UpdateRequiredScreen extends ConsumerStatefulWidget {
  const UpdateRequiredScreen({super.key});

  @override
  ConsumerState<UpdateRequiredScreen> createState() => _UpdateRequiredScreenState();
}

class _UpdateRequiredScreenState extends ConsumerState<UpdateRequiredScreen> {
  UpdateOffer? _offer;
  bool _checking = true;

  @override
  void initState() {
    super.initState();
    _check();
    WidgetsBinding.instance.addPostFrameCallback((_) => _handlePending());
  }

  Future<void> _check() async {
    setState(() => _checking = true);
    final result = await ref.read(updateCheckerProvider).checkNow();
    if (!mounted) return;
    setState(() {
      _offer = result.outcome == UpdateOutcome.available ? result.offer : null;
      _checking = false;
    });
  }

  /// The SOS tile, widget and check-in alert still open the SOS countdown
  /// while blocked. Widget and share requests are dropped.
  void _handlePending() {
    if (!mounted) return;
    ref.read(pendingWidgetActionProvider.notifier).consume();
    final image = ref.read(pendingSharedImageProvider.notifier).consume();
    if (image != null) ref.read(sharedImageDeleterProvider)(image);
    final route = ref.read(pendingLaunchRouteProvider.notifier).consume();
    if (route != sosLaunchRoute) return;
    // Already on the SOS screen: pushing another would start a second countdown.
    final current = ref.read(routerProvider).routerDelegate.currentConfiguration.uri.path;
    if (current == '/sos') return;
    navigateToSos(context);
  }

  Future<void> _download() async {
    final offer = _offer;
    if (offer != null) {
      await downloadUpdate(context, ref, offer);
      return;
    }
    final opened = await ref.read(urlOpenerProvider)(Uri.parse(releasesPageUrl));
    if (!opened && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Couldn't open the download link.")),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(pendingLaunchRouteProvider, (previous, next) {
      if (next != null) WidgetsBinding.instance.addPostFrameCallback((_) => _handlePending());
    });
    ref.listen(pendingWidgetActionProvider, (previous, next) {
      if (next != null) WidgetsBinding.instance.addPostFrameCallback((_) => _handlePending());
    });
    ref.listen(pendingSharedImageProvider, (previous, next) {
      if (next != null) WidgetsBinding.instance.addPostFrameCallback((_) => _handlePending());
    });

    final installed = ref.watch(installedVersionProvider).value;
    final newest = _offer?.release.version ?? ref.watch(forcedUpdateProvider).minVersion;
    final primary = AppTheme.textPrimary(context);
    final offer = _offer;

    final thisVersion = installed == null ? 'This version' : 'This version ($installed)';
    final target = newest == null ? 'a newer version' : '$newest or newer';

    return PopScope(
      canPop: false,
      child: Scaffold(
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Icon(LucideIcons.download, size: 36, color: AppTheme.accent(context)),
              const SizedBox(height: 16),
              Text(
                'Please update Packurbag',
                key: const Key('updateRequiredTitle'),
                style: AppTextStyles.sectionTitle(color: primary),
              ),
              const SizedBox(height: 8),
              Text(
                '$thisVersion is no longer supported. Install $target to keep using the app. '
                'Your trips and documents stay on the phone.',
                style: AppTextStyles.body(color: primary),
              ),
              const SizedBox(height: 20),
              if (offer != null && offer.apkAsset != null) ...[
                UpdateInstallButton(offer: offer),
                const SizedBox(height: 8),
              ],
              OutlinedButton(
                onPressed: _download,
                child: const Text('Download'),
              ),
              TextButton(
                onPressed: _checking ? null : _check,
                child: Text(_checking ? 'Checking…' : 'Check again'),
              ),
              const SizedBox(height: 20),
              Text('Safety tools', style: AppTextStyles.bodyBold(color: primary)),
              const SizedBox(height: 8),
              Material(
                color: AppTheme.surfaceInput(context),
                borderRadius: BorderRadius.circular(12),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  children: [
                    _SafetyRow(
                      icon: LucideIcons.siren,
                      label: 'SOS',
                      onTap: () => navigateToSos(context),
                    ),
                    _SafetyRow(
                      icon: LucideIcons.heartPulse,
                      label: 'Emergency card',
                      onTap: () => context.push('/safety/emergency-card'),
                    ),
                    _SafetyRow(
                      icon: LucideIcons.smartphone,
                      label: 'Lost-phone card',
                      onTap: () => context.push('/safety/lost-phone'),
                    ),
                    _SafetyRow(
                      icon: LucideIcons.phone,
                      label: 'Emergency numbers',
                      onTap: () => context.push('/safety/emergency-numbers'),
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

class _SafetyRow extends StatelessWidget {
  const _SafetyRow({required this.icon, required this.label, required this.onTap});

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Icon(icon, color: AppTheme.accent(context)),
      title: Text(label),
      trailing: const Icon(LucideIcons.chevronRight, size: 18),
      onTap: onTap,
    );
  }
}
