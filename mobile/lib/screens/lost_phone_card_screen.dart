import 'package:android_intent_plus/android_intent.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../models/lost_phone_card.dart';
import '../providers/auth_provider.dart';
import '../providers/repository_providers.dart';
import '../theme/app_theme.dart';
import '../widgets/app_text_field.dart';
import '../widgets/sub_screen_header.dart';

/// What the screen says about the lock screen. Kept here so tests can check it.
const lostPhoneLockScreenNote =
    "Android doesn't let apps show anything on the lock screen. To help someone who finds your phone, "
    "paste this text into your phone's lock screen message in Settings. "
    'This card stays on this phone, encrypted, and is never uploaded.';

/// Opens the system security settings, where the lock screen message is set.
/// Needs no permission.
Future<void> openLockScreenSettings() async {
  await const AndroidIntent(action: 'android.settings.SECURITY_SETTINGS').launch();
}

enum _LoadState { loading, ready, unreadable }

/// Contact details for a person who finds the phone. Saved on this phone
/// only (encrypted). The screen can copy a ready-made message to paste into
/// Android's lock screen message.
class LostPhoneCardScreen extends ConsumerStatefulWidget {
  const LostPhoneCardScreen({super.key, this.openSettings = openLockScreenSettings});

  final Future<void> Function() openSettings;

  @override
  ConsumerState<LostPhoneCardScreen> createState() => _LostPhoneCardScreenState();
}

class _LostPhoneCardScreenState extends ConsumerState<LostPhoneCardScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  final _reward = TextEditingController();
  _LoadState _state = _LoadState.loading;
  LostPhoneCard? _card;
  bool _editing = false;
  bool _saving = false;

  String? get _userId => ref.read(authProvider).value?.id;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _email.dispose();
    _reward.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final userId = (await ref.read(authProvider.future))?.id;
    if (userId == null) return;
    final repository = ref.read(lostPhoneCardRepositoryProvider);
    LostPhoneCard? card;
    var unreadable = false;
    try {
      card = await repository.load(userId);
      unreadable = card == null && await repository.hasStoredData(userId);
    } on Object {
      unreadable = true;
    }
    if (!mounted) return;
    setState(() {
      _card = card;
      _state = unreadable ? _LoadState.unreadable : _LoadState.ready;
      _editing = !unreadable && card == null;
    });
  }

  void _startEditing() {
    final card = _card;
    _name.text = card?.ownerName ?? '';
    _phone.text = card?.phone ?? '';
    _email.text = card?.email ?? '';
    _reward.text = card?.rewardNote ?? '';
    setState(() => _editing = true);
  }

  Future<void> _save() async {
    final userId = _userId;
    if (userId == null) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final card = LostPhoneCard(
      ownerName: _name.text,
      phone: _phone.text,
      email: _email.text,
      rewardNote: _reward.text,
    );
    if (!card.isValid) return;
    setState(() => _saving = true);
    try {
      await ref.read(lostPhoneCardRepositoryProvider).save(userId, card);
      if (!mounted) return;
      setState(() {
        _card = card;
        _editing = false;
        _saving = false;
      });
    } on Object {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Couldn't save the card. Try again.")),
      );
    }
  }

  Future<void> _delete() async {
    final userId = _userId;
    if (userId == null) return;
    await ref.read(lostPhoneCardRepositoryProvider).delete(userId);
    if (!mounted) return;
    _name.clear();
    _phone.clear();
    _email.clear();
    _reward.clear();
    setState(() {
      _card = null;
      _state = _LoadState.ready;
      _editing = true;
    });
  }

  Future<void> _copy(LostPhoneCard card) async {
    await Clipboard.setData(ClipboardData(text: card.finderText));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Copied. Paste it into your lock screen message.')),
    );
  }

  Future<void> _openSettings() async {
    try {
      await widget.openSettings();
    } on Object {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Couldn't open Settings. Open it yourself and search for lock screen message.")),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            const SubScreenHeader(title: 'Lost-phone card'),
            Expanded(
              child: switch (_state) {
                _LoadState.loading => const Center(child: CircularProgressIndicator()),
                _LoadState.unreadable => _Unreadable(onStartOver: _delete),
                _LoadState.ready => _editing ? _form(context) : _view(context),
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _view(BuildContext context) {
    final card = _card!;
    final muted = AppTextStyles.caption(color: AppTheme.textMuted(context));
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(lostPhoneLockScreenNote, key: const Key('lockScreenNote'), style: muted),
        const SizedBox(height: 12),
        Text('WHAT A FINDER WOULD READ', style: AppTextStyles.tag(color: AppTheme.textMuted(context, opacity: 0.4))),
        const SizedBox(height: 8),
        Container(
          key: const Key('finderPreview'),
          decoration: AppTheme.flatCard(context),
          padding: const EdgeInsets.all(14),
          child: Text(card.finderText, style: AppTextStyles.body(color: AppTheme.textPrimary(context))),
        ),
        const SizedBox(height: 12),
        FilledButton.icon(
          key: const Key('copyText'),
          onPressed: () => _copy(card),
          icon: const Icon(LucideIcons.copy, size: 16),
          label: const Text('Copy text'),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          key: const Key('openLockSettings'),
          onPressed: _openSettings,
          icon: const Icon(LucideIcons.lock, size: 16),
          label: const Text('Open lock screen settings'),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            TextButton(key: const Key('editLostCard'), onPressed: _startEditing, child: const Text('Edit')),
            TextButton(key: const Key('deleteLostCard'), onPressed: _delete, child: const Text('Delete card')),
          ],
        ),
      ],
    );
  }

  Widget _form(BuildContext context) {
    final muted = AppTextStyles.caption(color: AppTheme.textMuted(context));
    return Form(
      key: _formKey,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(lostPhoneLockScreenNote, key: const Key('lockScreenNote'), style: muted),
          const SizedBox(height: 12),
          AppTextField(
            controller: _name,
            label: 'Your name',
            maxLength: lostPhoneNameMax,
            validator: (value) => LostPhoneCard(ownerName: value ?? '').nameError,
          ),
          const SizedBox(height: 12),
          AppTextField(
            controller: _phone,
            label: 'Phone number',
            keyboardType: TextInputType.phone,
            maxLength: lostPhonePhoneMax,
            validator: (value) {
              final text = (value ?? '').trim();
              if (text.isEmpty && _email.text.trim().isEmpty) return 'Add a phone number or an email';
              return text.isNotEmpty && !isValidLostPhoneNumber(text) ? 'A phone number has 7 to 15 digits' : null;
            },
          ),
          const SizedBox(height: 12),
          AppTextField(
            controller: _email,
            label: 'Email',
            keyboardType: TextInputType.emailAddress,
            maxLength: lostPhoneEmailMax,
            validator: (value) {
              final text = (value ?? '').trim();
              return text.isNotEmpty && !isValidLostPhoneEmail(text) ? 'Enter a valid email address' : null;
            },
          ),
          const SizedBox(height: 12),
          AppTextField(
            controller: _reward,
            label: 'Reward note (optional)',
            maxLength: lostPhoneRewardMax,
          ),
          const SizedBox(height: 16),
          FilledButton(
            key: const Key('saveLostCard'),
            onPressed: _saving ? null : _save,
            child: const Text('Save'),
          ),
          if (_card != null)
            TextButton(
              onPressed: _saving ? null : () => setState(() => _editing = false),
              child: const Text('Cancel'),
            ),
        ],
      ),
    );
  }
}

class _Unreadable extends StatelessWidget {
  const _Unreadable({required this.onStartOver});

  final VoidCallback onStartOver;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text("The saved card can't be read", style: AppTextStyles.bodyBold(color: AppTheme.textPrimary(context))),
            const SizedBox(height: 6),
            Text(
              'It may be damaged, or the phone lost its encryption key. You can start a new card; the old one is deleted.',
              textAlign: TextAlign.center,
              style: AppTextStyles.caption(color: AppTheme.textMuted(context)),
            ),
            const SizedBox(height: 16),
            FilledButton(key: const Key('startOverLost'), onPressed: onStartOver, child: const Text('Start over')),
          ],
        ),
      ),
    );
  }
}
