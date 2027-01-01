import 'dart:convert';

import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';
import '../utils.dart';

/// Standard validated text field — fixes LoginPage/RegisterPage previously
/// having no Form/validators at all. Styled as the design reference's flat
/// pill input (hint text, no floating label, muted tinted fill) rather than
/// Material's default outlined/floating-label field.
class AppTextField extends StatefulWidget {
  const AppTextField({
    super.key,
    required this.controller,
    required this.label,
    this.obscureText = false,
    this.keyboardType,
    this.validator,
    this.prefixIcon,
    this.textInputAction,
    this.showVisibilityToggle = false,
    this.maxLength,
    this.maxLines = 1,
  });

  final TextEditingController controller;
  final String label;
  final bool obscureText;
  final TextInputType? keyboardType;
  final String? Function(String?)? validator;
  final IconData? prefixIcon;
  final TextInputAction? textInputAction;

  /// Shows an eye icon that toggles [obscureText] locally, matching the
  /// design reference's inline show/hide control in the password field.
  final bool showVisibilityToggle;

  /// Stops typing at [maxLength] and shows a character counter.
  final int? maxLength;
  final int? maxLines;

  @override
  State<AppTextField> createState() => _AppTextFieldState();
}

class _AppTextFieldState extends State<AppTextField> {
  late bool _obscured = widget.obscureText;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: widget.controller,
      obscureText: _obscured,
      keyboardType: widget.keyboardType,
      textInputAction: widget.textInputAction,
      validator: widget.validator,
      maxLength: widget.maxLength,
      maxLines: widget.maxLines,
      style: AppTextStyles.body(color: AppTheme.textPrimary(context)),
      decoration: InputDecoration(
        hintText: widget.label,
        // Narrow fields (e.g. currency) would otherwise cut errors off.
        errorMaxLines: 3,
        hintStyle: AppTextStyles.body(color: AppTheme.textMuted(context, opacity: 0.35)),
        filled: true,
        fillColor: AppTheme.surfaceInput(context),
        prefixIcon: widget.prefixIcon != null
            ? Icon(widget.prefixIcon, size: 18, color: AppTheme.textMuted(context, opacity: 0.4))
            : null,
        suffixIcon: widget.showVisibilityToggle
            ? IconButton(
                icon: Icon(
                  _obscured ? LucideIcons.eye : LucideIcons.eyeOff,
                  size: 18,
                  color: AppTheme.textMuted(context, opacity: 0.4),
                ),
                onPressed: () => setState(() => _obscured = !_obscured),
              )
            : null,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppTheme.radiusLg),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppTheme.radiusLg),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppTheme.radiusLg),
          borderSide: BorderSide.none,
        ),
      ),
    );
  }
}

class Validators {
  Validators._();

  /// [max] mirrors the server's length limits (server/src/lib/validation.ts).
  static String? required(String? value, {String field = 'This field', int? max}) {
    if (value == null || value.trim().isEmpty) return '$field is required';
    return Validators.maxLength(value, max, field: field);
  }

  static String? maxLength(String? value, int? max, {String field = 'This field'}) {
    if (max != null && value != null && value.trim().length > max) {
      return '$field must be $max characters or fewer';
    }
    return null;
  }

  /// Three letters, like INR or USD. With [allowEmpty], blank is fine (the
  /// caller falls back to a default currency).
  static String? currency(String? value, {bool allowEmpty = false}) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) return allowEmpty ? null : 'Currency is required';
    if (!RegExp(r'^[A-Za-z]{3}$').hasMatch(trimmed)) return '3 letters, e.g. INR';
    return null;
  }

  /// Mirrors isValidEmail() in server/src/lib/email.ts, so the app accepts
  /// every address the server does (plus signs, long domains like
  /// .photography). The value is trimmed first because the pages send it
  /// trimmed, so a trailing space from the keyboard isn't an error.
  static String? email(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.isEmpty) return 'Email is required';
    final pattern = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]{2,}$');
    if (trimmed.length > 254 || !pattern.hasMatch(trimmed)) {
      return 'Enter a valid email address';
    }
    return null;
  }

  /// Mirrors the server's amount checks (validation.ts, `max: 1e12`).
  /// Accepts a decimal comma like "12,50" (see parseAmount). Blank is an
  /// error unless [allowEmpty]; zero is an error unless [allowZero].
  static String? amount(String? value, {bool allowEmpty = false, bool allowZero = false}) {
    if (value == null || value.trim().isEmpty) {
      return allowEmpty ? null : 'Enter a valid amount';
    }
    final parsed = parseAmount(value);
    // double.tryParse accepts "NaN" and "Infinity", which the server rejects.
    if (parsed == null || !parsed.isFinite || parsed < 0 || (parsed == 0 && !allowZero)) {
      return 'Enter a valid amount';
    }
    if (parsed > 1e12) return 'Amount is too large';
    return null;
  }

  /// Same rules as the server's passwordProblem() in recovery-codes.ts:
  /// 8 characters minimum, 72 bytes maximum (bcrypt ignores the rest).
  static String? password(String? value) {
    if (value == null || value.length < 8) return 'Password must be at least 8 characters';
    if (utf8.encode(value).length > 72) return 'Password is too long (72 characters at most)';
    return null;
  }

  static String? minLength(String? value, int length, {String field = 'This field'}) {
    if (value == null || value.length < length) {
      return '$field must be at least $length characters';
    }
    return null;
  }
}
