import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:share_plus/share_plus.dart';

import '../components/global_snackbar.dart';
import '../data/app_exception.dart';
import '../data/repositories/account_repository.dart';
import '../providers/account_providers.dart';
import '../providers/repository_providers.dart';
import '../theme/app_theme.dart';
import '../widgets/sub_screen_header.dart';

/// Shows how many recovery codes are left and creates new ones. Freshly
/// created codes are displayed once, here, and never again.
class RecoveryCodesScreen extends ConsumerStatefulWidget {
  const RecoveryCodesScreen({super.key});

  @override
  ConsumerState<RecoveryCodesScreen> createState() => _RecoveryCodesScreenState();
}

class _RecoveryCodesScreenState extends ConsumerState<RecoveryCodesScreen> {
  /// Codes just created, shown until the user confirms they've saved them.
  List<String>? _newCodes;
  bool _isGenerating = false;

  String get _codesAsText =>
      'Packurbag recovery codes\n'
      'Each code can be used once to reset your password.\n\n'
      '${_newCodes!.join('\n')}';

  Future<void> _generate({required bool replacing}) async {
    final password = await showDialog<String>(
      context: context,
      builder: (_) => _ConfirmPasswordDialog(replacing: replacing),
    );
    if (password == null || !mounted) return;

    setState(() => _isGenerating = true);
    try {
      final codes = await ref.read(accountRepositoryProvider).generateRecoveryCodes(password: password);
      if (!mounted) return;
      setState(() => _newCodes = codes);
      ref.invalidate(recoveryCodesStatusProvider);
    } on AppException catch (error) {
      if (mounted) GlobalSnackbar.show(context, error.message);
    } finally {
      if (mounted) setState(() => _isGenerating = false);
    }
  }

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: _codesAsText));
    if (mounted) GlobalSnackbar.show(context, 'Recovery codes copied', success: true);
  }

  Future<void> _share() => SharePlus.instance.share(ShareParams(text: _codesAsText));

  /// Leaving while new codes are on screen loses them for good, so ask first.
  Future<void> _confirmLeave() async {
    final leave = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Saved your codes?'),
        content: const Text(
          "You won't be able to see these codes again. If you haven't saved them, "
          "you'll need to create a new set.",
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Go back')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text("I've saved them")),
        ],
      ),
    );
    if (leave == true && mounted) {
      setState(() => _newCodes = null);
      context.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _newCodes == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmLeave();
      },
      child: Scaffold(
        body: SafeArea(
          child: Column(
            children: [
              const SubScreenHeader(title: 'Recovery codes'),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.all(24),
                  children: _newCodes != null ? _buildNewCodes(context) : _buildStatus(context),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _buildStatus(BuildContext context) {
    final statusAsync = ref.watch(recoveryCodesStatusProvider);
    final muted = AppTheme.textMuted(context, opacity: 0.7);
    return [
      Text(
        "Recovery codes let you reset your password if you forget it. Packurbag can't "
        'email you a reset link, so without a code there is no way back into your account.',
        style: AppTextStyles.body(color: muted),
      ),
      const SizedBox(height: 20),
      statusAsync.when(
        loading: () => const Center(child: Padding(
          padding: EdgeInsets.all(24),
          child: CircularProgressIndicator(),
        )),
        error: (error, _) => Text('$error', style: AppTextStyles.body(color: AppTheme.coral)),
        data: (status) => _StatusCard(status: status),
      ),
      const SizedBox(height: 20),
      PrimaryButton(
        label: (statusAsync.value?.isSetUp ?? false) ? 'Create new codes' : 'Set up recovery codes',
        busy: _isGenerating,
        onPressed: statusAsync.hasValue
            ? () => _generate(replacing: statusAsync.value?.isSetUp ?? false)
            : null,
      ),
      if (statusAsync.value?.isSetUp ?? false) ...[
        const SizedBox(height: 12),
        Text(
          'Creating new codes cancels all of your old ones.',
          textAlign: TextAlign.center,
          style: AppTextStyles.caption(color: AppTheme.textMuted(context, opacity: 0.5)),
        ),
      ],
    ];
  }

  List<Widget> _buildNewCodes(BuildContext context) {
    final codes = _newCodes!;
    return [
      Container(
        padding: const EdgeInsets.all(14),
        decoration: AppTheme.flatCard(context, color: AppTheme.amber.withValues(alpha: 0.15)),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(LucideIcons.triangleAlert, size: 18, color: AppTheme.amber),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                "Save these now: write them down, or keep them in a password manager. "
                "This is the only time they'll be shown. Each code works once.",
                style: AppTextStyles.label(color: AppTheme.textPrimary(context)),
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 16),
      Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
        decoration: AppTheme.flatCard(context),
        child: Column(
          children: [
            for (var i = 0; i < codes.length; i++)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: [
                    SizedBox(
                      width: 24,
                      child: Text('${i + 1}.',
                          style: AppTextStyles.caption(color: AppTheme.textMuted(context, opacity: 0.4))),
                    ),
                    SelectableText(
                      codes[i],
                      style: AppTextStyles.bodyBold(color: AppTheme.textPrimary(context))
                          .copyWith(fontFamily: 'monospace', letterSpacing: 1.5),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
      const SizedBox(height: 16),
      Row(
        children: [
          Expanded(
            child: OutlinedButton.icon(
              onPressed: _copy,
              icon: const Icon(LucideIcons.copy, size: 16),
              label: const Text('Copy'),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: OutlinedButton.icon(
              onPressed: _share,
              icon: const Icon(LucideIcons.share2, size: 16),
              label: const Text('Save or share'),
            ),
          ),
        ],
      ),
      const SizedBox(height: 20),
      PrimaryButton(
        label: "I've saved my codes",
        onPressed: () => setState(() => _newCodes = null),
      ),
    ];
  }
}

class _StatusCard extends StatelessWidget {
  const _StatusCard({required this.status});

  final RecoveryCodesStatus? status;

  @override
  Widget build(BuildContext context) {
    final s = status;
    final (IconData icon, Color color, String title, String detail) = switch (s) {
      null || RecoveryCodesStatus(isSetUp: false) => (
          LucideIcons.shieldAlert,
          AppTheme.coral,
          'Not set up',
          "If you forget your password, you won't be able to reset it.",
        ),
      RecoveryCodesStatus(remaining: 0) => (
          LucideIcons.shieldAlert,
          AppTheme.coral,
          'All codes used',
          'Create a new set so you can still reset your password.',
        ),
      RecoveryCodesStatus(isRunningLow: true) => (
          LucideIcons.shieldAlert,
          AppTheme.amber,
          '${s.remaining} of ${s.total} codes left',
          'Consider creating a new set soon.',
        ),
      _ => (
          LucideIcons.shieldCheck,
          AppTheme.accent(context),
          '${s.remaining} of ${s.total} codes left',
          'Created ${DateFormat('d MMM yyyy').format(s.generatedAt!.toLocal())}.',
        ),
    };
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: AppTheme.flatCard(context),
      child: Row(
        children: [
          Icon(icon, color: color),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: AppTextStyles.bodyBold(color: AppTheme.textPrimary(context))),
                const SizedBox(height: 2),
                Text(detail, style: AppTextStyles.caption(color: AppTheme.textMuted(context, opacity: 0.6))),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Asks for the current password before creating codes. Returns the
/// password, or null if cancelled.
class _ConfirmPasswordDialog extends StatefulWidget {
  const _ConfirmPasswordDialog({required this.replacing});

  final bool replacing;

  @override
  State<_ConfirmPasswordDialog> createState() => _ConfirmPasswordDialogState();
}

class _ConfirmPasswordDialogState extends State<_ConfirmPasswordDialog> {
  final _controller = TextEditingController();
  bool _obscured = true;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    if (_controller.text.isEmpty) return;
    Navigator.pop(context, _controller.text);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.replacing ? 'Create new codes?' : 'Confirm your password'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            widget.replacing
                ? 'Your old codes will stop working. Enter your password to continue.'
                : 'Enter your password to create your recovery codes.',
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _controller,
            autofocus: true,
            obscureText: _obscured,
            onSubmitted: (_) => _submit(),
            decoration: InputDecoration(
              hintText: 'Password',
              suffixIcon: IconButton(
                icon: Icon(_obscured ? LucideIcons.eye : LucideIcons.eyeOff, size: 18),
                onPressed: () => setState(() => _obscured = !_obscured),
              ),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        TextButton(onPressed: _submit, child: const Text('Continue')),
      ],
    );
  }
}
