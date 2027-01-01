import 'dart:async';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../components/sheet_messenger.dart';
import '../data/app_exception.dart';
import '../models/travel_document.dart';
import '../providers/documents_providers.dart';
import '../providers/repository_providers.dart';
import '../services/notification_service.dart';
import '../theme/app_theme.dart';
import '../utils.dart';
import '../utils/date_text_parser.dart';
import 'app_text_field.dart';
import 'attachment_kind.dart';
import 'multi_photo_picker.dart';

/// Add/edit form for a single photo-journal entry (e.g. "Day 1") within a trip.
Future<void> showDocumentFormSheet(
  BuildContext context, {
  required String userId,
  required String tripId,
  TravelDocument? documentToEdit,
}) {
  return showFormSheet(
    context,
    builder: (context) => DocumentFormSheet(
      userId: userId,
      tripId: tripId,
      documentToEdit: documentToEdit,
    ),
  );
}

class DocumentFormSheet extends ConsumerStatefulWidget {
  const DocumentFormSheet({
    super.key,
    required this.userId,
    required this.tripId,
    this.documentToEdit,
  });

  final String userId;
  final String tripId;
  final TravelDocument? documentToEdit;

  @override
  ConsumerState<DocumentFormSheet> createState() => _DocumentFormSheetState();
}

class _DocumentFormSheetState extends ConsumerState<DocumentFormSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _titleController;
  late final TextEditingController _notesController;
  late List<String> _existingPhotoPaths;
  final List<XFile> _newPhotos = [];
  bool _isSubmitting = false;
  DateTime? _expiry;
  int _leadDays = defaultDocumentReminderLeadDays;
  bool _reminderOn = true;
  bool _notificationsOff = false;
  bool _scanning = false;
  List<ExpiryCandidate> _suggestions = const [];

  bool get _isEditing => widget.documentToEdit != null;

  @override
  void initState() {
    super.initState();
    final editing = widget.documentToEdit;
    _titleController = TextEditingController(text: editing?.title ?? '');
    _notesController = TextEditingController(text: editing?.notes ?? '');
    _existingPhotoPaths = List.of(editing?.imagePaths ?? []);
    _expiry = editing?.expiryDate;
    if (editing?.expiryDate != null) {
      _reminderOn = editing!.reminderLeadDays != null;
      _leadDays = editing.reminderLeadDays ?? defaultDocumentReminderLeadDays;
    }
  }

  Future<void> _pickExpiry() async {
    final today = todayDate();
    final picked = await showDatePicker(
      context: context,
      initialDate: _expiry ?? DateTime(today.year + 1, today.month, today.day),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      helpText: 'Expiry date',
    );
    if (picked == null || !mounted) return;
    _setExpiry(DateTime.utc(picked.year, picked.month, picked.day));
  }

  void _setExpiry(DateTime day) {
    setState(() => _expiry = day);
    if (_reminderOn) _askForNotificationPermission();
  }

  /// Asked for when a reminder is set, not before, so the prompt makes sense.
  Future<void> _askForNotificationPermission() async {
    final allowed = await ref.read(notificationServiceProvider).requestPermissionIfNeeded();
    if (mounted) setState(() => _notificationsOff = !allowed);
  }

  Future<void> _chooseLead(int? value) async {
    if (value == null) return;
    if (value == _noReminder) {
      setState(() => _reminderOn = false);
      return;
    }
    var days = value;
    if (value == _customLead) {
      final custom = await _askCustomLead();
      if (custom == null || !mounted) return;
      days = custom;
    }
    setState(() {
      _reminderOn = true;
      _leadDays = days;
    });
    unawaited(_askForNotificationPermission());
  }

  Future<int?> _askCustomLead() {
    final controller = TextEditingController();
    return showDialog<int>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Remind me how many days before?'),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(hintText: '1 to 365'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancel')),
          TextButton(
            onPressed: () {
              final days = int.tryParse(controller.text.trim());
              Navigator.pop(dialogContext, days != null && days >= 1 && days <= 365 ? days : null);
            },
            child: const Text('Set'),
          ),
        ],
      ),
    ).whenComplete(controller.dispose);
  }

  /// Looks for an expiry date in newly added pictures, on this phone only.
  Future<void> _scanForExpiry(List<XFile> photos) async {
    final images = photos.where((p) => isImageAttachment(p.path)).toList();
    if (images.isEmpty) return;
    setState(() => _scanning = true);
    try {
      final recognizer = ref.read(textRecognizerProvider);
      final lines = <String>[];
      for (final photo in images) {
        lines.addAll(await recognizer.recognizeLines(photo.path));
      }
      if (!mounted) return;
      final dayFirst = isDayFirstLocale(Localizations.localeOf(context).toString());
      final found = suggestExpiry(lines, todayDate(), dayFirst: dayFirst);
      setState(() => _suggestions = found);
    } on Object catch (error) {
      // Never log what was read, only the error type.
      if (kDebugMode) debugPrint('Expiry scan failed: ${error.runtimeType}');
      if (mounted) SheetMessenger.show(context, "Couldn't read the text from this photo.");
    } finally {
      if (mounted) setState(() => _scanning = false);
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isSubmitting = true);
    final repo = ref.read(documentsRepositoryProvider);
    final title = capitalizeWords(_titleController.text);
    final notes = _notesController.text.trim();
    try {
      if (_isEditing) {
        await repo.updateDocument(
          userId: widget.userId,
          documentId: widget.documentToEdit!.id,
          title: title,
          notes: notes,
          existingPhotoPaths: _existingPhotoPaths,
          newPhotos: _newPhotos,
          expiryDate: _expiry,
          reminderLeadDays: _expiry != null && _reminderOn ? _leadDays : null,
        );
      } else {
        await repo.addDocument(
          userId: widget.userId,
          tripId: widget.tripId,
          title: title,
          notes: notes,
          photos: _newPhotos,
          expiryDate: _expiry,
          reminderLeadDays: _expiry != null && _reminderOn ? _leadDays : null,
        );
      }
      await refreshDocumentReminders(
        documents: repo,
        notifications: ref.read(notificationServiceProvider),
        userId: widget.userId,
      );
      if (!mounted) return;
      ref.invalidate(documentsProvider((userId: widget.userId, tripId: widget.tripId)));
      ref.invalidate(allDocumentsProvider(widget.userId));
      Navigator.pop(context);
    } on Exception catch (error) {
      if (!mounted) return;
      SheetMessenger.show(
        context,
        error is AppException ? saveErrorMessage(error) : "Couldn't save this. Please try again.",
      );
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Future<void> _delete() async {
    setState(() => _isSubmitting = true);
    try {
      await ref.read(documentsRepositoryProvider).deleteDocument(
            userId: widget.userId,
            documentId: widget.documentToEdit!.id,
          );
      await refreshDocumentReminders(
        documents: ref.read(documentsRepositoryProvider),
        notifications: ref.read(notificationServiceProvider),
        userId: widget.userId,
      );
      if (!mounted) return;
      ref.invalidate(documentsProvider((userId: widget.userId, tripId: widget.tripId)));
      ref.invalidate(allDocumentsProvider(widget.userId));
      Navigator.pop(context);
    } on Exception catch (error) {
      if (!mounted) return;
      SheetMessenger.show(
        context,
        error is AppException ? saveErrorMessage(error) : "Couldn't save this. Please try again.",
      );
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 20,
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                _isEditing ? 'Edit entry' : 'New photo entry',
                style: Theme.of(context)
                    .textTheme
                    .titleLarge
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 4),
              Text(
                'Stored only on this device — never uploaded.',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
              ),
              const SizedBox(height: 20),
              AppTextField(
                controller: _titleController,
                label: 'Title (e.g. "Day 1")',
                validator: (v) => Validators.required(v, field: 'Title'),
              ),
              const SizedBox(height: 16),
              AppTextField(
                controller: _notesController,
                label: 'Notes (optional)',
              ),
              const SizedBox(height: 16),
              MultiPhotoPicker(
                existingPhotoPaths: _existingPhotoPaths,
                newPhotos: _newPhotos,
                onRemoveExisting: (path) => setState(() => _existingPhotoPaths.remove(path)),
                onRemoveNew: (photo) => setState(() => _newPhotos.remove(photo)),
                onPhotosPicked: (photos) {
                  setState(() => _newPhotos.addAll(photos));
                  _scanForExpiry(photos);
                },
                allowAnyFile: true,
              ),
              if (_scanning || _suggestions.isNotEmpty) ...[
                const SizedBox(height: 12),
                _ExpirySuggestions(
                  scanning: _scanning,
                  candidates: _suggestions,
                  onUse: (candidate) {
                    setState(() => _suggestions = const []);
                    _setExpiry(candidate.date);
                  },
                ),
              ],
              const SizedBox(height: 16),
              _ExpiryField(
                expiry: _expiry,
                leadDays: _reminderOn ? _leadDays : _noReminder,
                notificationsOff: _notificationsOff,
                onPick: _pickExpiry,
                onClear: () => setState(() {
                  _expiry = null;
                  _notificationsOff = false;
                }),
                onLeadChanged: _chooseLead,
              ),
              const SizedBox(height: 20),
              if (_isEditing) ...[
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Theme.of(context).colorScheme.error,
                  ),
                  onPressed: _isSubmitting ? null : _delete,
                  icon: const Icon(LucideIcons.trash2),
                  label: const Text('Delete entry'),
                ),
                const SizedBox(height: 12),
              ],
              FilledButton(
                onPressed: _isSubmitting ? null : _submit,
                child: _isSubmitting
                    ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(_isEditing ? 'Save changes' : 'Save entry'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

const _noReminder = 0;
const _customLead = -1;

class _ExpiryField extends StatelessWidget {
  const _ExpiryField({
    required this.expiry,
    required this.leadDays,
    required this.notificationsOff,
    required this.onPick,
    required this.onClear,
    required this.onLeadChanged,
  });

  final DateTime? expiry;
  final int leadDays;
  final bool notificationsOff;
  final VoidCallback onPick;
  final VoidCallback onClear;
  final ValueChanged<int?> onLeadChanged;

  @override
  Widget build(BuildContext context) {
    final leads = {...documentReminderLeadChoices, if (leadDays > 0) leadDays}.toList()..sort();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InkWell(
          onTap: onPick,
          borderRadius: BorderRadius.circular(12),
          child: InputDecorator(
            decoration: InputDecoration(
              labelText: 'Expiry date (optional)',
              suffixIcon: expiry == null
                  ? const Icon(LucideIcons.calendar)
                  : IconButton(
                      tooltip: 'Clear expiry date',
                      icon: const Icon(LucideIcons.x),
                      onPressed: onClear,
                    ),
            ),
            child: Text(expiry == null ? 'Not set' : DateFormat('d MMM yyyy').format(expiry!)),
          ),
        ),
        if (expiry != null) ...[
          const SizedBox(height: 12),
          DropdownButtonFormField<int>(
            key: ValueKey(leadDays),
            initialValue: leadDays,
            decoration: const InputDecoration(labelText: 'Remind me'),
            items: [
              const DropdownMenuItem(value: _noReminder, child: Text('No reminder')),
              for (final days in leads)
                DropdownMenuItem(value: days, child: Text('$days days before')),
              const DropdownMenuItem(value: _customLead, child: Text('Custom…')),
            ],
            onChanged: onLeadChanged,
          ),
          if (notificationsOff && leadDays != _noReminder)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                'Notifications are off. Turn them on in Settings to get this reminder.',
                style: AppTextStyles.caption(color: Theme.of(context).colorScheme.error),
              ),
            ),
        ],
      ],
    );
  }
}

class _ExpirySuggestions extends StatelessWidget {
  const _ExpirySuggestions({
    required this.scanning,
    required this.candidates,
    required this.onUse,
  });

  final bool scanning;
  final List<ExpiryCandidate> candidates;
  final ValueChanged<ExpiryCandidate> onUse;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (scanning)
          Row(
            children: [
              const SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              const SizedBox(width: 8),
              Text(
                'Looking for an expiry date…',
                style: AppTextStyles.caption(color: AppTheme.textMuted(context, opacity: 0.7)),
              ),
            ],
          )
        else ...[
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final candidate in candidates)
                ActionChip(
                  avatar: const Icon(LucideIcons.calendarCheck, size: 16),
                  label: Text('Use ${DateFormat('d MMM yyyy').format(candidate.date)}'),
                  onPressed: () => onUse(candidate),
                ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Read on your phone. Nothing is uploaded.',
            style: AppTextStyles.caption(color: AppTheme.textMuted(context, opacity: 0.7)),
          ),
        ],
      ],
    );
  }
}
