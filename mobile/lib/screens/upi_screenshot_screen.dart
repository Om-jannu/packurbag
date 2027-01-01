import 'dart:io';

import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../data/app_exception.dart';
import '../models/trip.dart';
import '../providers/auth_provider.dart';
import '../providers/expense_save.dart';
import '../providers/repository_providers.dart';
import '../providers/trip_providers.dart';
import '../services/share_intake_service.dart';
import '../theme/app_theme.dart';
import '../utils.dart';
import '../utils/date_text_parser.dart';
import '../utils/upi_parser.dart';
import '../widgets/app_text_field.dart';
import '../widgets/empty_state.dart';
import '../widgets/expense_form_sheet.dart';
import '../widgets/load_error_state.dart';
import '../widgets/sub_screen_header.dart';
import '../widgets/trip_form_sheet.dart';

/// Exposes the trip choice for tests.
@visibleForTesting
class UpiScreenshotScreenTestHooks {
  static String? defaultTripId(List<Trip> trips, DateTime now) =>
      _UpiScreenshotScreenState.defaultTripId(trips, now);
}

/// "Add expense from screenshot": a payment screenshot shared to the app is
/// read on this phone, the user checks every field, and only then it is saved
/// as an expense with the screenshot attached as its receipt.
///
/// Nothing is saved on its own. The recognised text is never stored or logged.
/// The transaction reference is shown for the user's information and is part
/// of the expense only if they turn the switch on.
class UpiScreenshotScreen extends ConsumerStatefulWidget {
  const UpiScreenshotScreen({super.key, required this.imagePath});

  /// The cache copy made by the native share intake.
  final String imagePath;

  @override
  ConsumerState<UpiScreenshotScreen> createState() => _UpiScreenshotScreenState();
}

class _UpiScreenshotScreenState extends ConsumerState<UpiScreenshotScreen> {
  final _formKey = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _amount = TextEditingController();
  final _currency = TextEditingController(text: 'INR');

  late final Future<void> Function(String path) _deleteFile;
  String _category = expenseCategories.last;
  String? _tripId;
  DateTime? _date;
  UpiPayment? _payment;
  bool _reading = true;
  bool _readFailed = false;
  bool _addReference = false;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _deleteFile = ref.read(sharedImageDeleterProvider);
    if (isSharedImagePath(widget.imagePath)) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _read());
    } else {
      _reading = false;
    }
  }

  @override
  void dispose() {
    // The screenshot now lives encrypted in the receipt store (if saved); the
    // cache copy is not needed any more either way.
    _deleteFile(widget.imagePath);
    _title.dispose();
    _amount.dispose();
    _currency.dispose();
    super.dispose();
  }

  Future<void> _read() async {
    try {
      final lines = await ref.read(textRecognizerProvider).recognizeLines(widget.imagePath);
      if (!mounted) return;
      final dayFirst = isDayFirstLocale(Localizations.localeOf(context).toString());
      final payment = parseUpiScreenshot(lines, dayFirst: dayFirst);
      setState(() {
        _payment = payment;
        _reading = false;
        if (_amount.text.trim().isEmpty && payment.amount != null) {
          _amount.text = formatAmountForInput(payment.amount!);
        }
        if (_title.text.trim().isEmpty) {
          _title.text = payment.payeeName ?? 'UPI payment';
        }
        final d = payment.dateTime;
        if (_date == null && d != null) _date = DateTime(d.year, d.month, d.day, 12);
      });
    } on Object catch (error) {
      // Only the type: the text of a payment screenshot is never logged.
      if (kDebugMode) debugPrint('Screenshot read failed: ${error.runtimeType}');
      if (!mounted) return;
      setState(() {
        _reading = false;
        _readFailed = true;
      });
    }
  }

  /// The trip that includes today, else the next upcoming one, else the first.
  static String? defaultTripId(List<Trip> trips, DateTime now) {
    if (trips.isEmpty) return null;
    final today = DateTime(now.year, now.month, now.day);
    DateTime day(DateTime d) => DateTime(d.year, d.month, d.day);
    for (final t in trips) {
      if (!day(t.startDate).isAfter(today) && !day(t.endDate).isBefore(today)) return t.id;
    }
    final upcoming = trips.where((t) => day(t.startDate).isAfter(today)).toList()
      ..sort((a, b) => a.startDate.compareTo(b.startDate));
    return (upcoming.isNotEmpty ? upcoming.first : trips.first).id;
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date ?? DateTime.now(),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked != null && mounted) {
      setState(() => _date = DateTime(picked.year, picked.month, picked.day, 12));
    }
  }

  String _finalTitle() {
    var title = capitalizeWords(_title.text);
    final reference = _payment?.reference;
    if (_addReference && reference != null) {
      final suffix = ' · ref $reference';
      if (title.length + suffix.length > 200) title = title.substring(0, 200 - suffix.length);
      title = '$title$suffix';
    }
    return title;
  }

  Future<void> _save(String userId) async {
    final tripId = _tripId;
    if (tripId == null || !_formKey.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    try {
      final now = DateTime.now();
      final saved = await saveNewExpense(
        ref,
        userId: userId,
        tripId: tripId,
        title: _finalTitle(),
        amount: parseAmount(_amount.text)!,
        currency: _currency.text.trim().toUpperCase(),
        category: _category,
        date: _date ?? DateTime(now.year, now.month, now.day, 12),
        receipts: [XFile(widget.imagePath)],
        messenger: messenger,
      );
      messenger.showSnackBar(SnackBar(content: Text(saved.receiptError ?? 'Expense added')));
      navigator.pop();
    } on AppException catch (error) {
      if (mounted) setState(() => _error = saveErrorMessage(error));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final userId = ref.watch(authProvider).value?.id;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            const SubScreenHeader(title: 'Add expense from screenshot'),
            Expanded(child: _body(context, userId)),
          ],
        ),
      ),
    );
  }

  Widget _body(BuildContext context, String? userId) {
    if (!isSharedImagePath(widget.imagePath)) {
      return const EmptyState(
        icon: LucideIcons.imageOff,
        title: 'No screenshot to read',
        message: 'Share a payment screenshot to Packurbag from your gallery or UPI app.',
      );
    }
    if (userId == null) {
      return const EmptyState(
        icon: LucideIcons.logIn,
        title: 'Sign in first',
        message: 'Sign in to Packurbag, then share the screenshot again.',
      );
    }
    final trips = ref.watch(tripsProvider(userId));
    return trips.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, _) => LoadErrorState(
        error: error,
        onRetry: () => ref.invalidate(tripsProvider(userId)),
      ),
      data: (list) {
        if (list.isEmpty) {
          return EmptyState(
            icon: LucideIcons.briefcase,
            title: 'Create a trip first',
            message: 'An expense belongs to a trip.',
            action: FilledButton(
              onPressed: () => showTripFormSheet(context, userId: userId),
              child: const Text('Create trip'),
            ),
          );
        }
        _tripId ??= defaultTripId(list, DateTime.now());
        if (!list.any((t) => t.id == _tripId)) _tripId = defaultTripId(list, DateTime.now());
        return _form(context, userId, list);
      },
    );
  }

  Widget _form(BuildContext context, String userId, List<Trip> trips) {
    final muted = AppTheme.textMuted(context);
    final payment = _payment;
    return Form(
      key: _formKey,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(AppTheme.radiusMd),
            child: Container(
              height: 160,
              color: AppTheme.surfaceMuted(context),
              alignment: Alignment.center,
              child: Image.file(
                File(widget.imagePath),
                fit: BoxFit.contain,
                cacheHeight: 480,
                errorBuilder: (_, _, _) => Icon(LucideIcons.image, color: muted),
              ),
            ),
          ),
          const SizedBox(height: 12),
          if (_reading)
            Row(
              children: [
                const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                const SizedBox(width: 10),
                Text('Reading the screenshot on this phone…', style: AppTextStyles.caption(color: muted)),
              ],
            )
          else if (_readFailed)
            _note(context, LucideIcons.scanText, "Couldn't read this screenshot. Fill in the details yourself.")
          else if (payment != null && payment.isEmpty)
            _note(context, LucideIcons.scanText, "This doesn't look like a payment screenshot. Fill in the details yourself.")
          else
            Text(
              'Read on this phone. Nothing is uploaded. Check each field before saving.',
              style: AppTextStyles.caption(color: muted),
            ),
          if (payment != null &&
              (payment.status == UpiStatus.failed || payment.status == UpiStatus.pending)) ...[
            const SizedBox(height: 12),
            _note(
              context,
              LucideIcons.triangleAlert,
              "This payment doesn't look successful. You can still save it.",
              key: const Key('statusWarning'),
              color: AppTheme.coral,
            ),
          ],
          const SizedBox(height: 16),
          DropdownButtonFormField<String>(
            key: const Key('tripPicker'),
            initialValue: _tripId,
            isExpanded: true,
            decoration: _dropdownDecoration(context, 'Trip'),
            items: [
              for (final t in trips)
                DropdownMenuItem(value: t.id, child: Text(t.title, overflow: TextOverflow.ellipsis)),
            ],
            onChanged: (value) => setState(() => _tripId = value),
          ),
          const SizedBox(height: 16),
          AppTextField(
            controller: _title,
            label: 'What was it for?',
            validator: (v) => Validators.required(v, max: 200),
          ),
          if (payment != null && (payment.payeeUpiId != null || payment.payeePhone != null)) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                if (payment.payeeUpiId != null)
                  ActionChip(
                    key: const Key('upiIdChip'),
                    avatar: const Icon(LucideIcons.atSign, size: 16),
                    label: Text(payment.payeeUpiId!),
                    onPressed: () => setState(() => _title.text = payment.payeeUpiId!),
                  ),
                if (payment.payeePhone != null)
                  ActionChip(
                    key: const Key('phoneChip'),
                    avatar: const Icon(LucideIcons.phone, size: 16),
                    label: Text(_maskedPhone(payment.payeePhone!)),
                    onPressed: () => setState(() => _title.text = 'UPI to ${_maskedPhone(payment.payeePhone!)}'),
                  ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text('Tap to use as the title.', style: AppTextStyles.caption(color: muted)),
            ),
          ],
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                flex: 2,
                child: AppTextField(
                  controller: _amount,
                  label: 'Amount',
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  validator: Validators.amount,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: AppTextField(
                  controller: _currency,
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
            children: [
              for (final category in expenseCategories)
                ChoiceChip(
                  label: Text(category),
                  selected: category == _category,
                  onSelected: (_) => setState(() => _category = category),
                ),
            ],
          ),
          const SizedBox(height: 16),
          InkWell(
            key: const Key('dateField'),
            onTap: _pickDate,
            borderRadius: BorderRadius.circular(12),
            child: InputDecorator(
              decoration: InputDecoration(
                labelText: 'Date',
                suffixIcon: _date == null
                    ? null
                    : IconButton(
                        tooltip: 'Use today instead',
                        icon: const Icon(LucideIcons.x),
                        onPressed: () => setState(() => _date = null),
                      ),
              ),
              child: Text(DateFormat('d MMM yyyy').format(_date ?? DateTime.now())),
            ),
          ),
          if (payment?.reference != null) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppTheme.surfaceMuted(context),
                borderRadius: BorderRadius.circular(AppTheme.radiusMd),
              ),
              child: Row(
                children: [
                  const Icon(LucideIcons.hash, size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '${payment!.referenceLabel ?? 'Reference'}: ${payment.reference}',
                      key: const Key('referenceText'),
                      style: AppTextStyles.caption(color: AppTheme.textPrimary(context)),
                    ),
                  ),
                ],
              ),
            ),
            SwitchListTile(
              key: const Key('referenceSwitch'),
              contentPadding: EdgeInsets.zero,
              title: const Text('Add the reference to the title'),
              subtitle: const Text('Off by default. The reference is not saved otherwise.'),
              value: _addReference,
              onChanged: (v) => setState(() => _addReference = v),
            ),
          ],
          const SizedBox(height: 8),
          Text(
            'The screenshot is attached to the expense as its receipt and stays on this phone.',
            style: AppTextStyles.caption(color: muted),
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!, key: const Key('saveError'), style: AppTextStyles.caption(color: AppTheme.coral)),
          ],
          const SizedBox(height: 16),
          FilledButton(
            key: const Key('saveExpense'),
            onPressed: _saving ? null : () => _save(userId),
            child: _saving
                ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
                : const Text('Add expense'),
          ),
        ],
      ),
    );
  }

  /// "••••3210": a phone number is shown by its last 4 digits only.
  static String _maskedPhone(String phone) {
    final digits = phone.replaceAll(RegExp(r'\D'), '');
    final tail = digits.length >= 4 ? digits.substring(digits.length - 4) : digits;
    return '••••$tail';
  }

  InputDecoration _dropdownDecoration(BuildContext context, String label) => InputDecoration(
        labelText: label,
        filled: true,
        fillColor: AppTheme.surfaceInput(context),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppTheme.radiusLg),
          borderSide: BorderSide.none,
        ),
      );

  Widget _note(BuildContext context, IconData icon, String text, {Key? key, Color? color}) {
    return Container(
      key: key,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppTheme.surfaceMuted(context),
        borderRadius: BorderRadius.circular(AppTheme.radiusMd),
      ),
      child: Row(
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Text(text, style: AppTextStyles.caption(color: AppTheme.textPrimary(context))),
          ),
        ],
      ),
    );
  }
}
