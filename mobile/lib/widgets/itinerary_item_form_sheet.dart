import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../components/sheet_messenger.dart';
import '../data/app_exception.dart';
import '../data/trip_edits.dart';
import '../models/itinerary_item.dart';
import '../providers/repository_providers.dart';
import '../providers/trip_providers.dart';
import '../utils.dart';
import 'app_text_field.dart';
import 'priority_badge.dart';

/// Add/edit form for a single itinerary item within a trip.
Future<void> showItineraryItemFormSheet(
  BuildContext context, {
  required String userId,
  required String tripId,
  ItineraryItem? itemToEdit,
}) {
  return showFormSheet(
    context,
    builder: (context) => ItineraryItemFormSheet(
      userId: userId,
      tripId: tripId,
      itemToEdit: itemToEdit,
    ),
  );
}

class ItineraryItemFormSheet extends ConsumerStatefulWidget {
  const ItineraryItemFormSheet({
    super.key,
    required this.userId,
    required this.tripId,
    this.itemToEdit,
  });

  final String userId;
  final String tripId;
  final ItineraryItem? itemToEdit;

  @override
  ConsumerState<ItineraryItemFormSheet> createState() => _ItineraryItemFormSheetState();
}

class _ItineraryItemFormSheetState extends ConsumerState<ItineraryItemFormSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _textController;
  late final TextEditingController _locationController;
  late DateTime _date;
  late int _priority;
  bool _isSubmitting = false;

  bool get _isEditing => widget.itemToEdit != null;

  @override
  void initState() {
    super.initState();
    final editing = widget.itemToEdit;
    _textController = TextEditingController(text: editing?.text ?? '');
    _locationController = TextEditingController(text: editing?.location ?? '');
    // Stored dates are calendar days in UTC fields (see utils.dart).
    _date = editing == null ? DateTime.now() : calendarDayOf(editing.date);
    _priority = editing?.priority ?? TodoPriority.neutral.value;
  }

  @override
  void dispose() {
    _textController.dispose();
    _locationController.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime.now().subtract(const Duration(days: 365)),
      lastDate: DateTime.now().add(const Duration(days: 365 * 2)),
    );
    if (picked != null) setState(() => _date = picked);
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isSubmitting = true);
    final repo = ref.read(itineraryRepositoryProvider);
    final text = capitalizeWords(_textController.text);
    final location = capitalizeWords(_locationController.text);
    try {
      if (_isEditing) {
        await repo.updateItem(
          userId: widget.userId,
          tripId: widget.tripId,
          itemId: widget.itemToEdit!.id,
          text: text,
          date: _date,
          priority: _priority,
          location: location,
        );
        if (!mounted) return;
        final itemId = widget.itemToEdit!.id;
        ref.read(tripsProvider(widget.userId).notifier).updateTripLocally(
              widget.tripId,
              (t) => updateItineraryItem(
                t,
                itemId,
                (i) => i.copyWith(
                  text: text,
                  date: toStoredDate(_date),
                  priority: _priority,
                  location: location,
                ),
              ),
            );
      } else {
        await repo.addItem(
          userId: widget.userId,
          tripId: widget.tripId,
          text: text,
          date: _date,
          priority: _priority,
          location: location,
        );
        if (!mounted) return;
        // The add returns no item, so fetch it in the background.
        unawaited(ref.read(tripsProvider(widget.userId).notifier).refresh(afterWrite: true));
      }
      Navigator.pop(context);
    } on AppException catch (error) {
      if (!mounted) return;
      SheetMessenger.show(context, saveErrorMessage(error));
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Future<void> _delete() async {
    setState(() => _isSubmitting = true);
    try {
      await ref.read(itineraryRepositoryProvider).deleteItem(
            userId: widget.userId,
            tripId: widget.tripId,
            itemId: widget.itemToEdit!.id,
          );
      if (!mounted) return;
      final itemId = widget.itemToEdit!.id;
      ref.read(tripsProvider(widget.userId).notifier).updateTripLocally(
            widget.tripId,
            (t) => removeItineraryItem(t, itemId),
          );
      Navigator.pop(context);
    } on AppException catch (error) {
      if (!mounted) return;
      SheetMessenger.show(context, saveErrorMessage(error));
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
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              _isEditing ? 'Edit itinerary item' : 'Add itinerary item',
              style: Theme.of(context)
                  .textTheme
                  .titleLarge
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 20),
            AppTextField(
              controller: _textController,
              label: 'What are you doing?',
              validator: (v) => Validators.required(v, max: 500),
            ),
            const SizedBox(height: 16),
            AppTextField(
              controller: _locationController,
              label: 'Location (optional)',
              prefixIcon: LucideIcons.mapPin,
              validator: (v) => Validators.maxLength(v, 200, field: 'Location'),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: TodoPriority.values.map((p) {
                return ChoiceChip(
                  label: Text(p.label),
                  selected: p.value == _priority,
                  onSelected: (_) => setState(() => _priority = p.value),
                );
              }).toList(),
            ),
            const SizedBox(height: 16),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(LucideIcons.calendarClock),
              title: Text(DateFormat('EEE, d MMM yyyy').format(_date)),
              trailing: TextButton(onPressed: _pickDate, child: const Text('Change')),
            ),
            const SizedBox(height: 16),
            if (_isEditing) ...[
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: Theme.of(context).colorScheme.error,
                ),
                onPressed: _isSubmitting ? null : _delete,
                icon: const Icon(LucideIcons.trash2),
                label: const Text('Delete item'),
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
                  : Text(_isEditing ? 'Save changes' : 'Add item'),
            ),
          ],
        ),
      ),
    );
  }
}
