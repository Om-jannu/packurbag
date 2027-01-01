import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/emergency_card.dart';
import '../providers/auth_provider.dart';
import '../providers/repository_providers.dart';
import '../theme/app_theme.dart';
import '../widgets/app_text_field.dart';
import '../widgets/sub_screen_header.dart';

/// The SOS contacts, read from the same SharedPreferences key the SOS screen
/// writes. The card shows them but never keeps its own copy.
Future<List<({String name, String phone})>> readSosContacts() async {
  final prefs = await SharedPreferences.getInstance();
  final contacts = <({String name, String phone})>[];
  for (final raw in prefs.getStringList('emergencyContacts') ?? const <String>[]) {
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      contacts.add((name: decoded['name'] as String, phone: decoded['phone'] as String));
    } catch (_) {
      final parts = raw.split(',');
      if (parts.length >= 2) {
        contacts.add((name: parts.first, phone: parts.sublist(1).join(',')));
      }
    }
  }
  return contacts;
}

enum _LoadState { loading, ready, unreadable }

/// The emergency card: blood group, allergies, notes and home country, kept
/// on this phone only (encrypted). It is readable offline once the phone is
/// unlocked and the app is open. It is not shown on the lock screen.
class EmergencyCardScreen extends ConsumerStatefulWidget {
  const EmergencyCardScreen({super.key, this.fromSos = false});

  /// True when opened from the SOS screen, which already has its own
  /// countdown running behind it.
  final bool fromSos;

  @override
  ConsumerState<EmergencyCardScreen> createState() => _EmergencyCardScreenState();
}

class _EmergencyCardScreenState extends ConsumerState<EmergencyCardScreen> {
  _LoadState _state = _LoadState.loading;
  EmergencyCard? _card;
  List<({String name, String phone})> _contacts = const [];
  bool _editing = false;
  bool _saving = false;
  String _blood = 'Unknown';
  final _allergies = TextEditingController();
  final _notes = TextEditingController();
  final _country = TextEditingController();

  String? get _userId => ref.read(authProvider).value?.id;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _allergies.dispose();
    _notes.dispose();
    _country.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final userId = (await ref.read(authProvider.future))?.id;
    if (userId == null) return;
    final repository = ref.read(emergencyCardRepositoryProvider);
    final contacts = await readSosContacts();
    EmergencyCard? card;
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
      _contacts = contacts;
      _state = unreadable ? _LoadState.unreadable : _LoadState.ready;
    });
  }

  void _startEditing() {
    final card = _card;
    _blood = card?.bloodGroup ?? 'Unknown';
    _allergies.text = card?.allergies ?? '';
    _notes.text = card?.medicalNotes ?? '';
    _country.text = card?.homeCountry ?? '';
    setState(() => _editing = true);
  }

  Future<void> _save() async {
    final userId = _userId;
    if (userId == null) return;
    setState(() => _saving = true);
    final card = EmergencyCard(
      bloodGroup: _blood,
      allergies: _allergies.text,
      medicalNotes: _notes.text,
      homeCountry: _country.text,
    );
    try {
      await ref.read(emergencyCardRepositoryProvider).save(userId, card);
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

  Future<void> _startOver() async {
    final userId = _userId;
    if (userId == null) return;
    await ref.read(emergencyCardRepositoryProvider).delete(userId);
    if (!mounted) return;
    setState(() {
      _card = null;
      _state = _LoadState.ready;
    });
  }

  Future<void> _openSosToEditContacts() async {
    final go = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Open SOS?'),
        content: const Text(
          'Contacts are managed on the SOS screen. Opening it starts its 10-second countdown. '
          'Slide to cancel, then add or remove contacts.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Not now')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Open SOS')),
        ],
      ),
    );
    if (go == true && mounted) unawaited(context.push('/sos'));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            const SubScreenHeader(title: 'Emergency card'),
            Expanded(
              child: switch (_state) {
                _LoadState.loading => const Center(child: CircularProgressIndicator()),
                _LoadState.unreadable => _Unreadable(onStartOver: _startOver),
                _LoadState.ready => _editing ? _form(context) : _view(context),
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _view(BuildContext context) {
    final card = _card;
    final muted = AppTextStyles.caption(color: AppTheme.textMuted(context));
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          'Saved on this phone only, encrypted. You can read it offline after you unlock your phone and open the app. '
          'It is not shown on the lock screen.',
          key: const Key('cardPrivacy'),
          style: muted,
        ),
        const SizedBox(height: 12),
        Container(
          decoration: AppTheme.flatCard(context),
          padding: const EdgeInsets.all(14),
          child: card == null || card.isEmpty
              ? Text(
                  'No details saved yet.',
                  key: const Key('cardEmpty'),
                  style: AppTextStyles.body(color: AppTheme.textMuted(context)),
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _Field(label: 'Blood group', value: card.bloodGroup),
                    _Field(label: 'Allergies', value: card.allergies),
                    _Field(label: 'Medical notes', value: card.medicalNotes),
                    _Field(label: 'Home country', value: card.homeCountry),
                  ],
                ),
        ),
        const SizedBox(height: 8),
        FilledButton.icon(
          key: const Key('editCard'),
          onPressed: _startEditing,
          icon: const Icon(LucideIcons.pencil, size: 16),
          label: Text(card == null ? 'Add details' : 'Edit details'),
        ),
        const SizedBox(height: 20),
        Text('EMERGENCY CONTACTS', style: AppTextStyles.tag(color: AppTheme.textMuted(context, opacity: 0.4))),
        const SizedBox(height: 8),
        Container(
          decoration: AppTheme.flatCard(context),
          padding: const EdgeInsets.all(14),
          child: _contacts.isEmpty
              ? Text(
                  'No SOS contacts yet.',
                  key: const Key('noContacts'),
                  style: AppTextStyles.body(color: AppTheme.textMuted(context)),
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final contact in _contacts)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Text(
                          '${contact.name}  ${contact.phone}',
                          style: AppTextStyles.body(color: AppTheme.textPrimary(context)),
                        ),
                      ),
                  ],
                ),
        ),
        const SizedBox(height: 4),
        if (widget.fromSos)
          Text('Go back to the SOS screen to change your contacts.', style: muted)
        else
          TextButton(
            key: const Key('editContacts'),
            onPressed: _openSosToEditContacts,
            child: const Align(alignment: Alignment.centerLeft, child: Text('Edit contacts')),
          ),
        const SizedBox(height: 12),
        _LinkTile(
          icon: LucideIcons.phone,
          label: 'Emergency numbers by country',
          onTap: () => context.push('/safety/emergency-numbers'),
        ),
        const SizedBox(height: 8),
        _LinkTile(
          icon: LucideIcons.timer,
          label: 'Safety check-in',
          onTap: () => context.push('/safety/check-in'),
        ),
        const SizedBox(height: 8),
        _LinkTile(
          icon: LucideIcons.smartphone,
          label: 'Lost-phone card',
          onTap: () => context.push('/safety/lost-phone'),
        ),
      ],
    );
  }

  Widget _form(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        DropdownButtonFormField<String>(
          key: const Key('bloodGroupField'),
          initialValue: _blood,
          decoration: const InputDecoration(labelText: 'Blood group'),
          items: [for (final group in bloodGroups) DropdownMenuItem(value: group, child: Text(group))],
          onChanged: (value) => setState(() => _blood = value ?? 'Unknown'),
        ),
        const SizedBox(height: 12),
        AppTextField(
          controller: _allergies,
          label: 'Allergies',
          maxLength: emergencyAllergiesMax,
          maxLines: 3,
        ),
        const SizedBox(height: 12),
        AppTextField(
          controller: _notes,
          label: 'Medical notes (conditions, medicines)',
          maxLength: emergencyNotesMax,
          maxLines: 5,
        ),
        const SizedBox(height: 12),
        AppTextField(
          controller: _country,
          label: 'Home country',
          maxLength: emergencyCountryMax,
        ),
        const SizedBox(height: 16),
        FilledButton(
          key: const Key('saveCard'),
          onPressed: _saving ? null : _save,
          child: const Text('Save'),
        ),
        TextButton(
          onPressed: _saving ? null : () => setState(() => _editing = false),
          child: const Text('Cancel'),
        ),
      ],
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
            Text(
              "The saved card can't be read",
              style: AppTextStyles.bodyBold(color: AppTheme.textPrimary(context)),
            ),
            const SizedBox(height: 6),
            Text(
              'It may be damaged, or the phone lost its encryption key. You can start a new card; the old one is deleted.',
              textAlign: TextAlign.center,
              style: AppTextStyles.caption(color: AppTheme.textMuted(context)),
            ),
            const SizedBox(height: 16),
            FilledButton(
              key: const Key('startOver'),
              onPressed: onStartOver,
              child: const Text('Start over'),
            ),
          ],
        ),
      ),
    );
  }
}

class _Field extends StatelessWidget {
  const _Field({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: AppTextStyles.caption(color: AppTheme.textMuted(context))),
          const SizedBox(height: 2),
          Text(
            value.isEmpty ? 'Not set' : value,
            style: AppTextStyles.body(color: AppTheme.textPrimary(context)),
          ),
        ],
      ),
    );
  }
}

class _LinkTile extends StatelessWidget {
  const _LinkTile({required this.icon, required this.label, required this.onTap});

  final IconData icon;
  final String label;
  final VoidCallback onTap;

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
              Expanded(child: Text(label, style: AppTextStyles.body(color: AppTheme.textPrimary(context)))),
              Icon(LucideIcons.chevronRight, size: 18, color: AppTheme.textMuted(context, opacity: 0.3)),
            ],
          ),
        ),
      ),
    );
  }
}
