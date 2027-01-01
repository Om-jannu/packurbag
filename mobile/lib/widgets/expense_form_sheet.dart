import 'dart:async';

import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../components/sheet_messenger.dart';
import '../data/app_exception.dart';
import '../data/split_repository.dart';
import '../data/trip_edits.dart';
import '../models/expense.dart';
import '../models/trip.dart';
import '../providers/budget_alert_provider.dart';
import '../providers/expense_receipts_providers.dart';
import '../providers/repository_providers.dart';
import '../providers/split_providers.dart';
import '../providers/trip_providers.dart';
import '../theme/app_theme.dart';
import '../utils.dart';
import '../utils/date_text_parser.dart';
import '../utils/receipt_parser.dart';
import 'app_text_field.dart';
import 'expense_split_section.dart';
import 'multi_photo_picker.dart';

const expenseCategories = [
  'Lodging',
  'Food',
  'Transport',
  'Activities',
  'Shopping',
  'Other',
];

/// Add/edit form for a single expense within a trip.
Future<void> showExpenseFormSheet(
  BuildContext context, {
  required String userId,
  required String tripId,
  required String defaultCurrency,
  Expense? expenseToEdit,
}) {
  return showFormSheet(
    context,
    builder: (context) => ExpenseFormSheet(
      userId: userId,
      tripId: tripId,
      defaultCurrency: defaultCurrency,
      expenseToEdit: expenseToEdit,
    ),
  );
}

class ExpenseFormSheet extends ConsumerStatefulWidget {
  const ExpenseFormSheet({
    super.key,
    required this.userId,
    required this.tripId,
    required this.defaultCurrency,
    this.expenseToEdit,
  });

  final String userId;
  final String tripId;
  final String defaultCurrency;
  final Expense? expenseToEdit;

  @override
  ConsumerState<ExpenseFormSheet> createState() => _ExpenseFormSheetState();
}

class _ExpenseFormSheetState extends ConsumerState<ExpenseFormSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _titleController;
  late final TextEditingController _amountController;
  late final TextEditingController _currencyController;
  late String _category;
  List<String> _existingPhotoPaths = [];
  final List<XFile> _newPhotos = [];
  bool _isSubmitting = false;
  bool _scanning = false;
  bool _filledFromReceipt = false;

  /// The date read from a scanned receipt; null keeps the usual date (now
  /// for a new expense, unchanged for an edit).
  DateTime? _receiptDate;
  late final String _initialCurrency;

  /// Who paid and who shares this expense. People are added from the chooser
  /// sheet, so it is there even when only You are in the group.
  ExpenseSplitDraft? _splitDraft;

  bool get _isEditing => widget.expenseToEdit != null;

  @override
  void initState() {
    super.initState();
    final editing = widget.expenseToEdit;
    _titleController = TextEditingController(text: editing?.title ?? '');
    // Keep decimals: rounding here would silently change the amount on save.
    _amountController = TextEditingController(
      text: editing == null ? '' : formatAmountForInput(editing.amount),
    );
    _currencyController = TextEditingController(
      text: editing?.currency ?? widget.defaultCurrency,
    );
    _initialCurrency = _currencyController.text;
    _category = editing?.category ?? expenseCategories.first;
    _loadSplit();
    if (editing != null) {
      ref
          .read(expenseReceiptsRepositoryProvider)
          .fetchReceiptPhotos(userId: widget.userId, expenseId: editing.id)
          .then((photos) {
            if (mounted) setState(() => _existingPhotoPaths = photos);
          });
    }
  }

  Future<void> _loadSplit() async {
    try {
      final split = await ref
          .read(splitRepositoryProvider)
          .load(userId: widget.userId, tripId: widget.tripId);
      if (!mounted) return;
      final existing = widget.expenseToEdit == null ? null : split.splits[widget.expenseToEdit!.id];
      setState(() => _splitDraft = ExpenseSplitDraft(
          split.people,
          former: split.former,
          existing: existing,
          defaultToYou: widget.expenseToEdit == null,
          recentIds: split.recentIds,
          onAddPeople: _addPeople,
          total: widget.expenseToEdit?.amount,
        ));
    } on Object {
      // Splitting is optional; the form works without it.
    }
  }

  /// Creates people in the trip's group on the spot (saved at once on this
  /// phone, so they stay even if the expense is cancelled).
  Future<AddPeopleResult?> _addPeople(List<String> names) async {
    try {
      final result = await ref
          .read(splitRepositoryProvider)
          .addPeople(userId: widget.userId, tripId: widget.tripId, names: names);
      ref.invalidate(tripSplitProvider((userId: widget.userId, tripId: widget.tripId)));
      return result;
    } on Object {
      return null;
    }
  }

  /// Saves who paid and how it is shared, after the expense itself is saved.
  Future<void> _saveSplit(String expenseId) async {
    final draft = _splitDraft;
    if (draft == null) return;
    final repo = ref.read(splitRepositoryProvider);
    final result = draft.build(total: parseAmount(_amountController.text));
    try {
      if (result == null) {
        await repo.clearSplit(userId: widget.userId, tripId: widget.tripId, expenseId: expenseId);
      } else {
        await repo.setSplit(
          userId: widget.userId,
          tripId: widget.tripId,
          expenseId: expenseId,
          paidById: result.paidById,
          shares: result.shares,
          mode: result.mode,
          payers: result.payers,
        );
      }
      ref.invalidate(tripSplitProvider((userId: widget.userId, tripId: widget.tripId)));
    } on Object {
      // Local-only data: never fail the expense because of it.
    }
  }

  @override
  void dispose() {
    _splitDraft?.dispose();
    _titleController.dispose();
    _amountController.dispose();
    _currencyController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final splitProblem = _splitDraft?.validate(total: parseAmount(_amountController.text));
    if (splitProblem != null) {
      SheetMessenger.show(context, splitProblem);
      return;
    }
    setState(() => _isSubmitting = true);
    final repo = ref.read(expenseRepositoryProvider);
    final receiptsRepo = ref.read(expenseReceiptsRepositoryProvider);
    final title = capitalizeWords(_titleController.text);
    final amount = parseAmount(_amountController.text)!;
    final currency = _currencyController.text.trim().toUpperCase();
    try {
      String expenseId;
      Trip Function(Trip trip) patch;
      if (_isEditing) {
        expenseId = widget.expenseToEdit!.id;
        await repo.updateExpense(
          userId: widget.userId,
          tripId: widget.tripId,
          expenseId: expenseId,
          title: title,
          amount: amount,
          currency: currency,
          category: _category,
          date: _receiptDate,
        );
        final newDate = _receiptDate == null ? null : toStoredDateTime(_receiptDate!);
        patch = (t) => updateExpense(
              t,
              expenseId,
              (e) => e.copyWith(
                title: title,
                amount: amount,
                currency: currency,
                category: _category,
                date: newDate ?? e.date,
              ),
            );
      } else {
        final created = await repo.addExpense(
          userId: widget.userId,
          tripId: widget.tripId,
          title: title,
          amount: amount,
          currency: currency,
          category: _category,
          date: _receiptDate,
        );
        expenseId = created.id;
        patch = (t) => addExpense(t, created);
      }
      // The expense itself is already saved on the backend by this point —
      // if persisting its (purely local) receipt photos fails, that must
      // not look like the whole save failed, which would invite the user to
      // resubmit and create a duplicate expense. Report it separately and
      // still proceed to close the sheet.
      String? receiptError;
      if (_existingPhotoPaths.isNotEmpty || _newPhotos.isNotEmpty) {
        try {
          await receiptsRepo.saveReceiptPhotos(
            userId: widget.userId,
            expenseId: expenseId,
            existingPhotoPaths: _existingPhotoPaths,
            newPhotos: _newPhotos,
          );
        } catch (_) {
          receiptError = 'Expense saved, but attaching photos failed.';
        }
      }
      await _saveSplit(expenseId);
      if (!mounted) return;
      ref.read(tripsProvider(widget.userId).notifier).updateTripLocally(widget.tripId, patch);
      ref.invalidate(
        expenseReceiptsProvider((userId: widget.userId, expenseId: expenseId)),
      );
      final messenger = ScaffoldMessenger.of(context);
      if (receiptError != null) {
        messenger.showSnackBar(SnackBar(content: Text(receiptError)));
      }
      final alerts = ref.read(budgetAlertServiceProvider);
      Navigator.pop(context);
      // Budget alerts (80% and 100%) after the sheet closed; never blocks or
      // fails the save.
      unawaited(alerts.checkAndAnnounce(
        userId: widget.userId,
        tripId: widget.tripId,
        messenger: messenger,
      ));
    } on AppException catch (error) {
      if (!mounted) return;
      SheetMessenger.show(context, saveErrorMessage(error));
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Future<void> _chooseReceiptSource() {
    return showModalBottomSheet<void>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(LucideIcons.camera),
              title: const Text('Take photo of receipt'),
              onTap: () {
                Navigator.pop(sheetContext);
                _scanReceipt(ImageSource.camera);
              },
            ),
            ListTile(
              leading: const Icon(LucideIcons.images),
              title: const Text('Choose receipt from gallery'),
              onTap: () {
                Navigator.pop(sheetContext);
                _scanReceipt(ImageSource.gallery);
              },
            ),
          ],
        ),
      ),
    );
  }

  /// Reads the receipt on this phone and fills in only the fields the user
  /// hasn't typed in. The photo is attached like any other receipt photo.
  Future<void> _scanReceipt(ImageSource source) async {
    final XFile? photo;
    try {
      photo = await ImagePicker().pickImage(
        source: source,
        maxWidth: 2048,
        maxHeight: 2048,
        imageQuality: 85,
      );
    } on Object {
      if (mounted) SheetMessenger.show(context, "Couldn't open the camera or gallery.");
      return;
    }
    if (photo == null || !mounted) return;
    setState(() => _scanning = true);
    final List<String> lines;
    try {
      lines = await ref.read(textRecognizerProvider).recognizeLines(photo.path);
    } on Object catch (error) {
      if (kDebugMode) debugPrint('Receipt scan failed: ${error.runtimeType}');
      if (mounted) {
        setState(() => _scanning = false);
        SheetMessenger.show(context, "Couldn't read this receipt. Fill in the details yourself.");
      }
      return;
    }
    if (!mounted) return;
    final dayFirst = isDayFirstLocale(Localizations.localeOf(context).toString());
    final receipt = parseReceipt(lines, dayFirst: dayFirst);
    var filled = false;
    setState(() {
      _scanning = false;
      _newPhotos.add(photo!);
      if (_titleController.text.trim().isEmpty && receipt.merchant != null) {
        _titleController.text = receipt.merchant!;
        filled = true;
      }
      if (_amountController.text.trim().isEmpty && receipt.amount != null) {
        _amountController.text = formatAmountForInput(receipt.amount!);
        filled = true;
      }
      if (_currencyController.text == _initialCurrency && receipt.currencyHint != null) {
        _currencyController.text = receipt.currencyHint!;
        filled = true;
      }
      if (_receiptDate == null && receipt.date != null) {
        final d = receipt.date!;
        _receiptDate = DateTime(d.year, d.month, d.day, 12);
        filled = true;
      }
      _filledFromReceipt = filled;
    });
    if (!filled) {
      SheetMessenger.show(context, 'No details found on this receipt. The photo is attached.');
    }
  }

  Future<void> _pickReceiptDate() async {
    final current = _receiptDate ?? DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked != null && mounted) {
      setState(() => _receiptDate = DateTime(picked.year, picked.month, picked.day, 12));
    }
  }

  Future<void> _delete() async {
    setState(() => _isSubmitting = true);
    try {
      final expenseId = widget.expenseToEdit!.id;
      await ref
          .read(expenseRepositoryProvider)
          .deleteExpense(
            userId: widget.userId,
            tripId: widget.tripId,
            expenseId: expenseId,
          );
      await ref
          .read(expenseReceiptsRepositoryProvider)
          .deleteReceiptPhotos(userId: widget.userId, expenseId: expenseId);
      if (!mounted) return;
      ref.read(tripsProvider(widget.userId).notifier).updateTripLocally(
            widget.tripId,
            (t) => removeExpense(t, expenseId),
          );
      ref.invalidate(
        expenseReceiptsProvider((userId: widget.userId, expenseId: expenseId)),
      );
      await ref.read(splitRepositoryProvider).clearSplit(
            userId: widget.userId,
            tripId: widget.tripId,
            expenseId: expenseId,
          );
      ref.invalidate(tripSplitProvider((userId: widget.userId, tripId: widget.tripId)));
      if (!mounted) return;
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
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                _isEditing ? 'Edit expense' : 'Add expense',
                style: Theme.of(
                  context,
                ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 20),
              AppTextField(
                controller: _titleController,
                label: 'What was it for?',
                validator: (v) => Validators.required(v, max: 200),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: AppTextField(
                      controller: _amountController,
                      label: 'Amount',
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      validator: Validators.amount,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: AppTextField(
                      controller: _currencyController,
                      label: 'Currency',
                      validator: Validators.currency,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: expenseCategories.map((category) {
                  return ChoiceChip(
                    label: Text(category),
                    selected: category == _category,
                    onSelected: (_) => setState(() => _category = category),
                  );
                }).toList(),
              ),
              const SizedBox(height: 16),
              if (_splitDraft != null) ...[
                ExpenseSplitSection(
                  draft: _splitDraft!,
                  refresh: _amountController,
                  amount: () => parseAmount(_amountController.text),
                  currency: () => _currencyController.text.trim().toUpperCase(),
                ),
                const SizedBox(height: 16),
              ],
              if (_filledFromReceipt) ...[
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: AppTheme.surfaceMuted(context),
                    borderRadius: BorderRadius.circular(AppTheme.radiusMd),
                  ),
                  child: Row(
                    children: [
                      const Icon(LucideIcons.scanText, size: 18),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Filled from the receipt. Check each field.',
                          style: AppTextStyles.caption(color: AppTheme.textPrimary(context)),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
              ],
              if (_receiptDate != null) ...[
                InkWell(
                  onTap: _pickReceiptDate,
                  borderRadius: BorderRadius.circular(12),
                  child: InputDecorator(
                    decoration: InputDecoration(
                      labelText: 'Date',
                      suffixIcon: IconButton(
                        tooltip: 'Use today instead',
                        icon: const Icon(LucideIcons.x),
                        onPressed: () => setState(() => _receiptDate = null),
                      ),
                    ),
                    child: Text(DateFormat('d MMM yyyy').format(_receiptDate!)),
                  ),
                ),
                const SizedBox(height: 16),
              ],
              OutlinedButton.icon(
                onPressed: _scanning || _isSubmitting ? null : _chooseReceiptSource,
                icon: _scanning
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(LucideIcons.scanText),
                label: Text(_scanning ? 'Reading receipt…' : 'Scan receipt'),
              ),
              const SizedBox(height: 4),
              Text(
                'Fills in the total, date and shop. Read on your phone; nothing is uploaded.',
                style: AppTextStyles.caption(color: AppTheme.textMuted(context, opacity: 0.6)),
              ),
              const SizedBox(height: 12),
              MultiPhotoPicker(
                existingPhotoPaths: _existingPhotoPaths,
                newPhotos: _newPhotos,
                onRemoveExisting: (path) =>
                    setState(() => _existingPhotoPaths.remove(path)),
                onRemoveNew: (photo) =>
                    setState(() => _newPhotos.remove(photo)),
                onPhotosPicked: (photos) =>
                    setState(() => _newPhotos.addAll(photos)),
              ),
              const SizedBox(height: 20),
              if (_isEditing) ...[
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Theme.of(context).colorScheme.error,
                  ),
                  onPressed: _isSubmitting ? null : _delete,
                  icon: const Icon(LucideIcons.trash2),
                  label: const Text('Delete expense'),
                ),
                const SizedBox(height: 12),
              ],
              if (_splitDraft != null)
                ListenableBuilder(
                  listenable: Listenable.merge([_splitDraft!, _amountController]),
                  builder: (context, _) {
                    final problem = _splitDraft!.validate(total: parseAmount(_amountController.text));
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (problem != null)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Text(
                              problem,
                              key: const Key('splitProblem'),
                              style: AppTextStyles.caption(color: Theme.of(context).colorScheme.error),
                            ),
                          ),
                        _submitButton(enabled: problem == null),
                      ],
                    );
                  },
                )
              else
                _submitButton(enabled: true),
            ],
          ),
        ),
      ),
    );
  }

  Widget _submitButton({required bool enabled}) {
    return FilledButton(
      onPressed: _isSubmitting || !enabled ? null : _submit,
      child: _isSubmitting
          ? const SizedBox(
              height: 20,
              width: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : Text(_isEditing ? 'Save changes' : 'Add expense'),
    );
  }
}
