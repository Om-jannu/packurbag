import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../data/local_vault.dart';
import '../data/vault_backup.dart';
import '../models/trip.dart';
import '../providers/auth_provider.dart';
import '../providers/documents_providers.dart';
import '../providers/repository_providers.dart';
import '../providers/trip_providers.dart';
import '../theme/app_theme.dart';
import '../widgets/app_text_field.dart';
import '../widgets/sub_screen_header.dart';

/// Picks a backup file and returns its bytes, or null when cancelled.
/// `.pkbvault` has no registered type, so any file can be chosen.
Future<Uint8List?> _pickBackupFile() async {
  final files = await FilePicker.pickFiles();
  if (files.isEmpty) return null;
  final file = files.first;
  if (file.path != null) {
    final onDisk = File(file.path!);
    // Checked before reading, so a huge file is never loaded into memory.
    if (await onDisk.length() > maxBackupFileBytes) {
      throw const BackupException(BackupException.tooLargeToImport);
    }
    return onDisk.readAsBytes();
  }
  return file.readAsBytes();
}

final backupFilePickerProvider = Provider<Future<Uint8List?> Function()>(
  (ref) => _pickBackupFile,
);

/// The PBKDF2 iteration count for new backups, and the lowest count a backup
/// may have. Only tests change them (to run fast).
final backupIterationsProvider = Provider<int>(
  (ref) => defaultBackupIterations,
);
final backupMinIterationsProvider = Provider<int>((ref) => minBackupIterations);

/// Opens the system "create document" dialog and writes the already
/// encrypted [bytes] where the user chooses. Returns false when the user
/// closes the dialog without saving. Nothing is written to a temp file.
Future<bool> _saveBackupFile(String fileName, Uint8List bytes) async {
  final saved = await FilePicker.saveFile(
    fileName: fileName,
    bytes: bytes,
    dialogTitle: 'Save backup',
  );
  return saved != null;
}

final backupFileSaverProvider =
    Provider<Future<bool> Function(String fileName, Uint8List bytes)>(
      (ref) => _saveBackupFile,
    );

String backupFileName(DateTime now) =>
    'packurbag-vault-${DateFormat('yyyy-MM-dd').format(now)}.$backupFileExtension';

/// "Weak", "Fair" or "Strong", a rough hint while typing.
String passwordStrength(String password) {
  if (password.length < minBackupPasswordLength) return 'Too short';
  var kinds = 0;
  if (RegExp(r'[a-z]').hasMatch(password)) kinds++;
  if (RegExp(r'[A-Z]').hasMatch(password)) kinds++;
  if (RegExp(r'[0-9]').hasMatch(password)) kinds++;
  if (RegExp(r'[^A-Za-z0-9]').hasMatch(password)) kinds++;
  if (password.length >= 16 || (password.length >= 12 && kinds >= 3)) {
    return 'Strong';
  }
  if (password.length >= 10 && kinds >= 2) return 'Fair';
  return 'Weak';
}

class VaultBackupScreen extends ConsumerStatefulWidget {
  const VaultBackupScreen({super.key});

  @override
  ConsumerState<VaultBackupScreen> createState() => _VaultBackupScreenState();
}

class _Preview {
  _Preview(this.backup, this.alreadyHere, this.noTrip);
  final DecodedBackup backup;
  final int alreadyHere;
  final int noTrip;
}

class _VaultBackupScreenState extends ConsumerState<VaultBackupScreen> {
  final _exportForm = GlobalKey<FormState>();
  final _exportPassword = TextEditingController();
  final _exportConfirm = TextEditingController();
  final _restorePassword = TextEditingController();

  bool _exporting = false;
  String? _exportMessage;

  Uint8List? _restoreFile;
  bool _restoring = false;
  String? _restoreError;
  String? _restoreMessage;
  _Preview? _preview;
  String? _fallbackTripId;

  @override
  void initState() {
    super.initState();
    _exportPassword.addListener(_onPasswordChanged);
  }

  void _onPasswordChanged() => setState(() {});

  @override
  void dispose() {
    _exportPassword.removeListener(_onPasswordChanged);
    // Passwords don't linger in the controllers after the screen closes.
    for (final c in [_exportPassword, _exportConfirm, _restorePassword]) {
      c.clear();
      c.dispose();
    }
    super.dispose();
  }

  String? get _userId => ref.read(authProvider).value?.id;

  Future<void> _export({required bool save}) async {
    final userId = _userId;
    if (userId == null || !_exportForm.currentState!.validate()) return;
    setState(() {
      _exporting = true;
      _exportMessage = null;
    });
    try {
      final read = await ref
          .read(documentsRepositoryProvider)
          .readAllForBackup(userId: userId);
      if (read.documents.isEmpty) {
        setState(
          () => _exportMessage = 'There are no documents to back up yet.',
        );
        return;
      }
      final file = await encodeBackup(
        read.documents,
        _exportPassword.text,
        iterations: ref.read(backupIterationsProvider),
      );
      final fileName = backupFileName(DateTime.now());
      if (save) {
        final saved = await ref.read(backupFileSaverProvider)(fileName, file);
        // The user closed the system dialog: not an error, nothing to report.
        if (!saved) return;
      } else {
        await ref
            .read(shareServiceProvider)
            .shareBytes(
              fileName: fileName,
              bytes: file,
              mimeType: backupMimeType,
            );
      }
      _exportPassword.clear();
      _exportConfirm.clear();
      final count = read.documents.length;
      setState(
        () => _exportMessage = [
          'Backup ${save ? 'saved' : 'created'} with $count ${count == 1 ? 'document' : 'documents'}. Keep the file and the password somewhere safe.',
          if (read.skipped > 0)
            '${read.skipped} could not be read on this phone and were left out.',
        ].join(' '),
      );
    } on BackupException catch (error) {
      setState(() => _exportMessage = error.message);
    } on Object {
      setState(
        () => _exportMessage = "Couldn't create the backup. Please try again.",
      );
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _chooseFile() async {
    setState(() {
      _restoreError = null;
      _restoreMessage = null;
      _preview = null;
    });
    try {
      final bytes = await ref.read(backupFilePickerProvider)();
      if (bytes == null || !mounted) return;
      setState(() => _restoreFile = bytes);
    } on BackupException catch (error) {
      setState(() => _restoreError = error.message);
    } on Object {
      setState(() => _restoreError = "Couldn't read that file.");
    }
  }

  Future<void> _open() async {
    final userId = _userId;
    final file = _restoreFile;
    if (userId == null || file == null || _restorePassword.text.isEmpty) return;
    setState(() {
      _restoring = true;
      _restoreError = null;
    });
    try {
      final backup = await decodeBackup(
        file,
        _restorePassword.text,
        minIterations: ref.read(backupMinIterationsProvider),
      );
      final here = await ref
          .read(documentsRepositoryProvider)
          .fetchAllDocuments(userId: userId);
      final hereIds = {for (final d in here) d.id};
      final tripIds = _tripIds(userId);
      final fresh = backup.documents.where((d) => !hereIds.contains(d.id));
      setState(() {
        _preview = _Preview(
          backup,
          backup.documents.length - fresh.length,
          fresh.where((d) => !tripIds.contains(d.tripId)).length,
        );
        _fallbackTripId = null;
      });
    } on BackupException catch (error) {
      setState(() => _restoreError = error.message);
    } on Object {
      setState(() => _restoreError = BackupException.wrongPasswordOrDamaged);
    } finally {
      if (mounted) setState(() => _restoring = false);
    }
  }

  Set<String> _tripIds(String userId) => {
    for (final t in ref.read(tripsProvider(userId)).value ?? const <Trip>[])
      t.id,
  };

  Future<void> _import() async {
    final userId = _userId;
    final preview = _preview;
    if (userId == null || preview == null) return;
    var newKeyAllowed = false;
    if (LocalVault.storageUnreadable) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Restore with a new key?'),
          content: const Text(
            'The old encryption key could not be read after the update. '
            'Restoring creates a new key and brings back the documents in '
            'this backup. Files saved only on this phone with the old key '
            'stay unreadable.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Restore'),
            ),
          ],
        ),
      );
      if (ok != true || !mounted) return;
      LocalVault.allowNewKeyForRestore();
      newKeyAllowed = true;
    }
    setState(() => _restoring = true);
    try {
      final documents = ref.read(documentsRepositoryProvider);
      final result = await documents.importFromBackup(
        userId: userId,
        documents: preview.backup.documents,
        existingTripIds: _tripIds(userId),
        fallbackTripId: _fallbackTripId,
      );
      await refreshDocumentReminders(
        documents: documents,
        notifications: ref.read(notificationServiceProvider),
        userId: userId,
      );
      ref.invalidate(allDocumentsProvider(userId));
      ref.invalidate(documentsProvider);
      _restorePassword.clear();
      setState(() {
        _preview = null;
        _restoreFile = null;
        _restoreMessage = [
          'Restored ${result.imported} ${result.imported == 1 ? 'document' : 'documents'}.',
          if (result.alreadyHere > 0)
            '${result.alreadyHere} already on this phone were left as they are.',
          if (result.skippedNoTrip > 0)
            '${result.skippedNoTrip} for trips not on this account were skipped.',
        ].join(' ');
      });
    } on Object {
      // A failed import must not leave the guard off: the next vault write
      // would make a new key without asking. Harmless if a key was stored.
      if (newKeyAllowed) LocalVault.markStorageUnreadable();
      setState(
        () => _restoreError =
            "Couldn't restore the backup. Nothing was overwritten.",
      );
    } finally {
      if (mounted) setState(() => _restoring = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final userId = ref.watch(authProvider).value?.id;
    final trips = userId == null
        ? const <Trip>[]
        : ref.watch(tripsProvider(userId)).value ?? const <Trip>[];
    final muted = AppTextStyles.caption(
      color: AppTheme.textMuted(context, opacity: 0.6),
    );
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            const SubScreenHeader(title: 'Back up documents'),
            Expanded(
              child: kIsWeb
                  ? const Center(
                      child: Text('Backups are available in the Android app.'),
                    )
                  : ListView(
                      padding: const EdgeInsets.all(24),
                      children: [
                        Text(
                          'Save all your travel documents and their photos in one '
                          'password-protected file. Save it to a folder on this phone or share it '
                          'to yourself; Packurbag never uploads it.',
                          style: AppTextStyles.body(
                            color: AppTheme.textPrimary(context),
                          ),
                        ),
                        const SizedBox(height: 20),
                        _sectionTitle(context, 'Create a backup'),
                        Form(
                          key: _exportForm,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              AppTextField(
                                controller: _exportPassword,
                                label: 'Backup password',
                                obscureText: true,
                                showVisibilityToggle: true,
                                prefixIcon: LucideIcons.lockKeyhole,
                                validator: (v) =>
                                    (v ?? '').length < minBackupPasswordLength
                                    ? 'Use at least $minBackupPasswordLength characters'
                                    : null,
                              ),
                              if (_exportPassword.text.isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.only(
                                    top: 4,
                                    left: 4,
                                  ),
                                  child: Text(
                                    'Strength: ${passwordStrength(_exportPassword.text)}',
                                    style: muted,
                                  ),
                                ),
                              const SizedBox(height: 12),
                              AppTextField(
                                controller: _exportConfirm,
                                label: 'Confirm password',
                                obscureText: true,
                                showVisibilityToggle: true,
                                prefixIcon: LucideIcons.lockKeyhole,
                                validator: (v) => v == _exportPassword.text
                                    ? null
                                    : 'Passwords do not match',
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'If you forget this password the backup cannot be opened. '
                          'Nobody, including Packurbag, can recover it.',
                          style: AppTextStyles.caption(color: AppTheme.coral),
                        ),
                        const SizedBox(height: 16),
                        PrimaryButton(
                          label: 'Create and share backup',
                          busy: _exporting,
                          onPressed: _exporting
                              ? null
                              : () => _export(save: false),
                        ),
                        const SizedBox(height: 8),
                        OutlinedButton.icon(
                          onPressed: _exporting
                              ? null
                              : () => _export(save: true),
                          icon: const Icon(LucideIcons.save),
                          label: const Text('Save to this phone'),
                        ),
                        if (_exporting) ...[
                          const SizedBox(height: 8),
                          Text(
                            'Encrypting. This can take a few seconds.',
                            style: muted,
                          ),
                        ],
                        if (_exportMessage != null) ...[
                          const SizedBox(height: 8),
                          Text(
                            _exportMessage!,
                            style: AppTextStyles.body(
                              color: AppTheme.textPrimary(context),
                            ),
                          ),
                        ],
                        const SizedBox(height: 32),
                        _sectionTitle(context, 'Restore from a backup'),
                        Text(
                          'Adds the documents from a backup to this phone. Documents already '
                          'here are never replaced.',
                          style: muted,
                        ),
                        const SizedBox(height: 12),
                        OutlinedButton.icon(
                          onPressed: _restoring ? null : _chooseFile,
                          icon: const Icon(LucideIcons.folderOpen),
                          label: Text(
                            _restoreFile == null
                                ? 'Choose backup file'
                                : 'Choose another file',
                          ),
                        ),
                        if (_restoreFile != null && _preview == null) ...[
                          const SizedBox(height: 12),
                          AppTextField(
                            controller: _restorePassword,
                            label: 'Backup password',
                            obscureText: true,
                            showVisibilityToggle: true,
                            prefixIcon: LucideIcons.lockKeyhole,
                          ),
                          const SizedBox(height: 12),
                          PrimaryButton(
                            label: 'Open backup',
                            busy: _restoring,
                            onPressed: _restoring ? null : _open,
                          ),
                          if (_restoring) ...[
                            const SizedBox(height: 8),
                            Text(
                              'Decrypting. This can take a few seconds.',
                              style: muted,
                            ),
                          ],
                        ],
                        if (_preview != null)
                          ..._previewSection(context, _preview!, trips),
                        if (_restoreError != null) ...[
                          const SizedBox(height: 8),
                          Text(
                            _restoreError!,
                            style: AppTextStyles.body(
                              color: Theme.of(context).colorScheme.error,
                            ),
                          ),
                        ],
                        if (_restoreMessage != null) ...[
                          const SizedBox(height: 8),
                          Text(
                            _restoreMessage!,
                            style: AppTextStyles.body(
                              color: AppTheme.textPrimary(context),
                            ),
                          ),
                        ],
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _previewSection(
    BuildContext context,
    _Preview preview,
    List<Trip> trips,
  ) {
    final total = preview.backup.documents.length;
    final parts = [
      '$total ${total == 1 ? 'document' : 'documents'}',
      if (preview.alreadyHere > 0)
        '${preview.alreadyHere} already on this phone',
      if (preview.noTrip > 0) '${preview.noTrip} for trips not on this account',
    ];
    return [
      const SizedBox(height: 12),
      Text(
        parts.join(', '),
        style: AppTextStyles.bodyBold(color: AppTheme.textPrimary(context)),
      ),
      if (preview.noTrip > 0) ...[
        const SizedBox(height: 12),
        DropdownButtonFormField<String?>(
          initialValue: _fallbackTripId,
          decoration: const InputDecoration(labelText: 'Put those in'),
          items: [
            const DropdownMenuItem(
              child: Text("Don't restore them"),
            ),
            for (final trip in trips)
              DropdownMenuItem(value: trip.id, child: Text(trip.title)),
          ],
          onChanged: (value) => setState(() => _fallbackTripId = value),
        ),
      ],
      const SizedBox(height: 12),
      PrimaryButton(
        label: 'Import',
        busy: _restoring,
        onPressed: _restoring ? null : _import,
      ),
    ];
  }

  Widget _sectionTitle(BuildContext context, String text) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Text(
      text,
      style: AppTextStyles.bodyBold(color: AppTheme.textPrimary(context)),
    ),
  );
}
