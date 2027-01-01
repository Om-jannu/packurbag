import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';

import '../data/update_checker.dart';
import '../providers/account_providers.dart';
import '../providers/auth_provider.dart';
import '../providers/theme_provider.dart';
import '../providers/update_providers.dart';
import '../theme/app_theme.dart';
import '../widgets/update_banner.dart';

// Every runtime permission a feature elsewhere in the app actually
// requests: microphone (voice input for Translate), location (Nearby
// Travelers discovery, SOS location sharing) and phone (SOS calling your
// emergency contact). Photos isn't listed: the system photo picker needs no
// permission, and the manifest doesn't declare one. Kept in one place so
// Profile is a genuine single source of truth for what the app can access.
@visibleForTesting
const profilePermissions = [Permission.microphone, Permission.location, Permission.phone];

class ProfilePage extends ConsumerStatefulWidget {
  const ProfilePage({super.key});

  @override
  ConsumerState<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends ConsumerState<ProfilePage> with WidgetsBindingObserver {
  Map<Permission, PermissionStatus> _permissionStatuses = {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadPermissionStatuses();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Picks up changes made in the system settings app.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _loadPermissionStatuses();
  }

  /// Reads the current status of each permission without prompting. This
  /// screen used to *request* all three every time it opened, which
  /// stacked system dialogs on top of each other (Android can also reject
  /// overlapping requests) and showed a "permanently denied" dialog per
  /// permission on every visit. Now nothing is asked until the user taps.
  Future<void> _loadPermissionStatuses() async {
    final statuses = await Future.wait(profilePermissions.map((permission) async {
      try {
        return await permission.status;
      } catch (_) {
        // No implementation on this platform (e.g. photos on web).
        return PermissionStatus.denied;
      }
    }));
    if (!mounted) return;
    setState(() {
      _permissionStatuses = Map.fromIterables(profilePermissions, statuses);
    });
  }

  /// Called when the user taps a permission's button.
  Future<PermissionStatus> _requestPermission(Permission permission) async {
    try {
      // permission_handler 13 can report `status` differently for Android's
      // "ask every time" choice, so permanent denial is read from what
      // request() returns. Once Android stops showing the prompt, request()
      // returns permanentlyDenied straight away and we go to Settings.
      final status = await permission.request();
      if (status.isPermanentlyDenied) {
        await _showPermanentlyDeniedDialog(permission);
      }
      return status;
    } catch (_) {
      // Some permissions (e.g. photo library) have no web implementation
      // and throw UnimplementedError there — this must never take down the
      // rest of the list, just report that one as unavailable.
      return PermissionStatus.denied;
    }
  }

  Future<void> _showPermanentlyDeniedDialog(Permission permission) async {
    final raw = permission.toString().split('.').last;
    final name = raw[0].toUpperCase() + raw.substring(1);
    final openSettings = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('$name permission'),
        content: Text(
          '$name access is turned off for Packurbag, and Android won\'t ask again. '
          'You can turn it on in the app settings.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Settings'),
          ),
        ],
      ),
    );
    if (openSettings == true) await openAppSettings();
  }

  Future<void> _logout() async {
    await ref.read(authProvider.notifier).logout();
    if (!mounted) return;
    context.go('/login');
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authProvider).value;
    final themeMode = ref.watch(themeModeProvider);

    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              decoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: AppTheme.borderMuted(context))),
              ),
              child: Text(
                'Profile',
                style: AppTextStyles.appBarTitle(color: AppTheme.textPrimary(context)),
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Center(
                    child: Container(
                      width: 68,
                      height: 68,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: AppTheme.accent(context).withValues(alpha: 0.1),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        LucideIcons.userCircle,
                        size: 36,
                        color: AppTheme.accent(context),
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  const _SectionLabel('User Details'),
                  const SizedBox(height: 6),
                  _DetailTile(
                    icon: LucideIcons.user,
                    label: 'Username',
                    value: user?.username ?? 'Unknown',
                  ),
                  const SizedBox(height: 8),
                  _DetailTile(
                    icon: LucideIcons.mail,
                    label: 'Email',
                    value: user?.userEmail ?? 'Unknown',
                  ),
                  const SizedBox(height: 20),
                  const _SectionLabel('Account security'),
                  const SizedBox(height: 6),
                  _NavTile(
                    icon: LucideIcons.lockKeyhole,
                    label: 'Change password',
                    onTap: () => context.push('/account/change-password'),
                  ),
                  const SizedBox(height: 8),
                  _RecoveryCodesTile(
                    onTap: () => context.push('/account/recovery-codes'),
                  ),
                  const SizedBox(height: 20),
                  const _SectionLabel('Documents'),
                  const SizedBox(height: 6),
                  _NavTile(
                    icon: LucideIcons.archive,
                    label: 'Back up documents',
                    onTap: () => context.push('/account/vault-backup'),
                  ),
                  const SizedBox(height: 20),
                  const _SectionLabel('Safety'),
                  const SizedBox(height: 6),
                  _NavTile(
                    icon: LucideIcons.heartPulse,
                    label: 'Emergency card',
                    subtitle: 'Saved on this phone only',
                    onTap: () => context.push('/safety/emergency-card'),
                  ),
                  const SizedBox(height: 8),
                  _NavTile(
                    icon: LucideIcons.timer,
                    label: 'Safety check-in',
                    onTap: () => context.push('/safety/check-in'),
                  ),
                  const SizedBox(height: 8),
                  _NavTile(
                    icon: LucideIcons.phone,
                    label: 'Emergency numbers',
                    onTap: () => context.push('/safety/emergency-numbers'),
                  ),
                  const SizedBox(height: 8),
                  _NavTile(
                    icon: LucideIcons.smartphone,
                    label: 'Lost-phone card',
                    subtitle: 'Saved on this phone only',
                    onTap: () => context.push('/safety/lost-phone'),
                  ),
                  const SizedBox(height: 20),
                  const _SectionLabel('Nearby Travelers'),
                  const SizedBox(height: 6),
                  _NavTile(
                    icon: LucideIcons.handCoins,
                    label: 'Payment requests',
                    subtitle: 'Alerts only while the app is open',
                    onTap: () => context.push('/split-requests'),
                  ),
                  const SizedBox(height: 8),
                  _NavTile(
                    icon: LucideIcons.userX,
                    label: 'Blocked travelers',
                    onTap: () => context.push('/account/blocked'),
                  ),
                  const SizedBox(height: 20),
                  const _SectionLabel('Appearance'),
                  const SizedBox(height: 6),
                  Container(
                    decoration: AppTheme.flatCard(context),
                    padding: const EdgeInsets.all(4),
                    child: Column(
                      children: ThemeMode.values.map((mode) {
                        return _ThemeOptionRow(
                          label: switch (mode) {
                            ThemeMode.system => 'Match system',
                            ThemeMode.light => 'Light',
                            ThemeMode.dark => 'Dark',
                          },
                          selected: themeMode == mode,
                          onTap: () => ref.read(themeModeProvider.notifier).setThemeMode(mode),
                        );
                      }).toList(),
                    ),
                  ),
                  const SizedBox(height: 20),
                  const _SectionLabel('Permissions'),
                  const SizedBox(height: 6),
                  Column(
                    children: [
                      for (final entry in _permissionStatuses.entries) ...[
                        if (entry.key != _permissionStatuses.entries.first.key)
                          const SizedBox(height: 8),
                        _PermissionRow(
                          permission: entry.key,
                          status: entry.value,
                          onTap: () => _requestPermission(entry.key).then((status) {
                            if (mounted) {
                              setState(() => _permissionStatuses[entry.key] = status);
                            }
                          }),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 20),
                  const _SectionLabel('About'),
                  const SizedBox(height: 6),
                  const _UpdateCheckTile(),
                  const SizedBox(height: 28),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: AppTheme.coral.withValues(alpha: 0.15),
                        foregroundColor: AppTheme.coral,
                        elevation: 0,
                      ),
                      onPressed: _logout,
                      icon: const Icon(LucideIcons.logOut, size: 18),
                      label: Text('Logout', style: AppTextStyles.bodyBold(color: AppTheme.coral)),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Center(
                    child: TextButton(
                      onPressed: () => context.push('/account/delete'),
                      child: Text(
                        'Delete account',
                        style: AppTextStyles.caption(color: AppTheme.textMuted(context))
                            .copyWith(decoration: TextDecoration.underline),
                      ),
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

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.label);
  final String label;

  @override
  Widget build(BuildContext context) {
    return Text(
      label.toUpperCase(),
      style: AppTextStyles.tag(color: AppTheme.textMuted(context, opacity: 0.4))
          .copyWith(letterSpacing: 0.5),
    );
  }
}

class _DetailTile extends StatelessWidget {
  const _DetailTile({required this.icon, required this.label, required this.value});

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: AppTheme.flatCard(context),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          Icon(icon, size: 18, color: AppTheme.textMuted(context)),
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: AppTextStyles.caption(color: AppTheme.textMuted(context, opacity: 0.4)),
              ),
              Text(
                value,
                style: AppTextStyles.bodyBold(color: AppTheme.textPrimary(context)),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ThemeOptionRow extends StatelessWidget {
  const _ThemeOptionRow({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(AppTheme.radiusMd),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        child: Row(
          children: [
            Container(
              width: 18,
              height: 18,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: selected ? AppTheme.accent(context) : AppTheme.textMuted(context, opacity: 0.25),
                  width: 2,
                ),
              ),
              child: selected
                  ? Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(color: AppTheme.accent(context), shape: BoxShape.circle),
                    )
                  : null,
            ),
            const SizedBox(width: 10),
            Text(label, style: AppTextStyles.body(color: AppTheme.textPrimary(context))),
          ],
        ),
      ),
    );
  }
}

class _PermissionRow extends StatelessWidget {
  const _PermissionRow({
    required this.permission,
    required this.status,
    required this.onTap,
  });

  final Permission permission;
  final PermissionStatus status;
  final VoidCallback onTap;

  static final _icons = {
    Permission.microphone: LucideIcons.mic,
    Permission.location: LucideIcons.mapPin,
    Permission.phone: LucideIcons.phone,
  };

  @override
  Widget build(BuildContext context) {
    final name = permission.toString().split('.').last;
    final label = name[0].toUpperCase() + name.substring(1);
    final isGranted = status.isGranted;
    final buttonLabel = status.isPermanentlyDenied
        ? 'Open Settings'
        : isGranted
            ? 'Enabled'
            : 'Enable';

    return Container(
      decoration: AppTheme.flatCard(context),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Icon(_icons[permission] ?? LucideIcons.shieldCheck,
                  size: 18, color: AppTheme.textMuted(context)),
              const SizedBox(width: 10),
              Text(label, style: AppTextStyles.body(color: AppTheme.textPrimary(context))),
            ],
          ),
          TextButton(
            onPressed: isGranted ? null : onTap,
            style: TextButton.styleFrom(
              backgroundColor:
                  isGranted ? Colors.transparent : AppTheme.accent(context).withValues(alpha: 0.1),
              foregroundColor: AppTheme.accent(context),
              disabledForegroundColor: AppTheme.accent(context),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
            ),
            child: Text(buttonLabel, style: AppTextStyles.tag(color: AppTheme.accent(context))),
          ),
        ],
      ),
    );
  }
}

class _NavTile extends StatelessWidget {
  const _NavTile({
    required this.icon,
    required this.label,
    required this.onTap,
    this.subtitle,
    this.subtitleColor,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final String? subtitle;
  final Color? subtitleColor;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(AppTheme.radiusLg),
        onTap: onTap,
        child: Ink(
          decoration: AppTheme.flatCard(context),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Icon(icon, size: 18, color: AppTheme.textMuted(context)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label, style: AppTextStyles.body(color: AppTheme.textPrimary(context))),
                    if (subtitle != null)
                      Text(
                        subtitle!,
                        style: AppTextStyles.caption(
                          color: subtitleColor ?? AppTheme.textMuted(context, opacity: 0.4),
                        ),
                      ),
                  ],
                ),
              ),
              Icon(LucideIcons.chevronRight, size: 18, color: AppTheme.textMuted(context, opacity: 0.3)),
            ],
          ),
        ),
      ),
    );
  }
}

/// Manual "Check for updates": ignores the once-a-day limit, then says the app
/// is up to date, opens the update sheet, or says GitHub could not be reached.
class _UpdateCheckTile extends ConsumerStatefulWidget {
  const _UpdateCheckTile();

  @override
  ConsumerState<_UpdateCheckTile> createState() => _UpdateCheckTileState();
}

class _UpdateCheckTileState extends ConsumerState<_UpdateCheckTile> {
  bool _checking = false;

  Future<void> _check() async {
    if (_checking) return;
    setState(() => _checking = true);
    final result = await ref.read(updateControllerProvider.notifier).checkNow();
    if (!mounted) return;
    setState(() => _checking = false);
    final offer = result.offer;
    switch (result.outcome) {
      case UpdateOutcome.available when offer != null:
        await showUpdateSheet(context, ref, offer);
      case UpdateOutcome.upToDate:
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("You're up to date")),
        );
      default:
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Couldn't reach GitHub right now. Try again later."),
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final version = ref.watch(installedVersionProvider).value;
    return _NavTile(
      icon: LucideIcons.download,
      label: 'Check for updates',
      subtitle: _checking
          ? 'Checking…'
          : version == null
              ? null
              : 'Version $version',
      onTap: _check,
    );
  }
}

/// Recovery codes entry, with a status line that turns red when the user
/// has no way to reset a forgotten password.
class _RecoveryCodesTile extends ConsumerWidget {
  const _RecoveryCodesTile({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(recoveryCodesStatusProvider).value;
    final (String? subtitle, Color? color) = switch (status) {
      null => (null, null),
      _ when !status.isSetUp => ('Not set up', AppTheme.coral),
      _ when status.remaining == 0 => ('All codes used, create new ones', AppTheme.coral),
      _ when status.isRunningLow => ('${status.remaining} left, create new ones soon', AppTheme.amber),
      _ => ('${status.remaining} of ${status.total} left', null),
    };
    return _NavTile(
      icon: LucideIcons.keyRound,
      label: 'Recovery codes',
      subtitle: subtitle,
      subtitleColor: color,
      onTap: onTap,
    );
  }
}
